// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.net

import android.content.Context
import android.util.Log
import computer.iroh.Connection
import computer.iroh.Endpoint
import computer.iroh.EndpointAddr
import computer.iroh.EndpointId
import computer.iroh.EndpointOptions
import computer.iroh.IrohAndroid
import computer.iroh.SecretKey
import computer.iroh.presetN0
import dev.andromac.core.Crypto
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.job
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.IOException
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.security.PrivateKey
import kotlin.concurrent.thread

/**
 * Dials the Mac from another network without a VPN (docs/PROTOCOL.md §7), once its owner turned that on.
 *
 * iroh finds a direct path or passes the bytes through a relay. It only carries them: what comes back is
 * a socket like any other, over which [dev.andromac.core.Session] runs the same pinned handshake as on
 * the local network. Nothing of iroh is loaded or running unless a dial is under way or up.
 */
internal object Remote {
    private val ALPN = "andromac/1".toByteArray()
    private const val DIAL_TIMEOUT_MS = 15_000L

    // The key follows from this phone's identity, so there is no second secret to keep.
    private fun secret(identity: PrivateKey) = Crypto.hkdf(ByteArray(32), identity.encoded, "AndroMac iroh", 32)

    /** This phone's iroh key as hex, which the Mac lets in. */
    fun id(store: Store): String? = store.remoteId ?: runCatching {
        SecretKey.fromBytes(secret(store.identity().first)).use { key -> key.public().use { it.toBytes().toHexString() } }
            .also { store.remoteId = it }
    }.getOrElse { Log.w(Link.TAG, "iroh is not available", it); null }

    @Volatile private var dialing: Job? = null

    /** Ends a [dial] under way, from any thread. */
    fun cancel() { dialing?.cancel() }

    fun dial(context: Context, mac: Protocol.Remote, identity: PrivateKey): Socket? {
        val id = mac.id ?: return null
        return try {
            IrohAndroid.installAndroidContext(context.applicationContext)
            runBlocking {
                dialing = coroutineContext.job
                val endpoint = Endpoint.bind(EndpointOptions(preset = presetN0(), secretKey = secret(identity)))
                var socket: Socket? = null
                try {
                    socket = withTimeoutOrNull(DIAL_TIMEOUT_MS) {
                        runCatching { endpoint.connect(EndpointAddr(EndpointId.fromString(id), mac.relay, emptyList()), ALPN) }.getOrNull()
                    }?.let { connection -> carry(endpoint, connection).also { leaveSpareRelays(endpoint, mac.relay) } }
                } finally {
                    // Without a socket nothing holds the endpoint, and one left open keeps its sockets and its relay.
                    if (socket == null) withContext(NonCancellable) {
                        endpoint.shutdown()
                        endpoint.close()
                    } else if (!isActive) socket.close()
                }
                socket
            }
        } catch (e: Exception) {
            Log.i(Link.TAG, "no way in from this network (${e.javaClass.simpleName})")
            null
        } catch (e: LinkageError) {
            Log.w(Link.TAG, "iroh is not available", e)
            null
        } finally {
            dialing = null
        }
    }

    /**
     * iroh asks all four of its relays about the network again and again, for as long as it is up, and that
     * keeps the mobile radio busy. This phone's own and the Mac's are the ones the link can use.
     */
    private fun leaveSpareRelays(endpoint: Endpoint, macs: String?) {
        thread(name = "remote-relays", isDaemon = true) {
            // The link may end meanwhile, and the endpoint with it.
            val _ = runCatching {
                runBlocking {
                    endpoint.online()
                    delay(30_000)               // by then it has compared them
                    val home = endpoint.addr().use { it.relayUrl() } ?: return@runBlocking
                    for (name in listOf("euc1-1", "use1-1", "usw1-1", "aps1-1")) {
                        val url = "https://$name.relay.n0.iroh.link./"
                        if (url != home && url != macs) { val _ = endpoint.removeRelay(url) }
                    }
                }
            }
        }
    }

    /** A socket whose other end is the stream to the Mac. Closing either ends both, and iroh with them. */
    private suspend fun carry(endpoint: Endpoint, connection: Connection): Socket {
        val stream = connection.openBi()
        val (near, far) = pair()
        fun end() {
            val _ = runCatching { near.close() }
            val _ = runCatching { far.close() }
            val _ = runCatching { connection.close(0, ByteArray(0)) }
        }
        val up = thread(name = "remote-up", isDaemon = true) {
            val _ = runCatching {
                val input = far.getInputStream()
                val buffer = ByteArray(65536)
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) break
                    runBlocking { stream.send().writeAll(buffer.copyOf(n)) }
                }
            }
            end()
        }
        thread(name = "remote-down", isDaemon = true) {
            val _ = runCatching {
                val output = far.getOutputStream()
                while (true) {
                    val bytes = runBlocking { stream.recv().read(65536u) }
                    if (bytes.isEmpty()) break
                    output.write(bytes)
                }
            }
            end()
            up.join()
            val _ = runCatching { runBlocking { endpoint.shutdown() }; endpoint.close() }
        }
        return near
    }

    /** Two ends of one loopback connection. Another app that gets to the port first is turned away. */
    private fun pair(): Pair<Socket, Socket> = ServerSocket(0, 4, InetAddress.getLoopbackAddress()).use { server ->
        server.soTimeout = 2_000
        val near = Socket(server.inetAddress, server.localPort)
        near.tcpNoDelay = true
        repeat(8) {
            val far = server.accept()
            if (far.port == near.localPort) return near to far.apply { tcpNoDelay = true }
            far.close()
        }
        near.close()
        throw IOException("loopback port taken")
    }
}
