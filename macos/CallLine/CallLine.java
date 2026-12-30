// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import android.content.AttributionSource;
import android.content.Context;
import android.content.ContextWrapper;
import android.media.AudioAttributes;
import android.media.AudioDeviceInfo;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioRecord;
import android.media.AudioTrack;
import android.media.MediaRecorder;
import android.os.Build;
import android.os.Looper;
import java.io.BufferedInputStream;
import java.io.DataInputStream;
import java.io.File;
import java.io.FileDescriptor;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.lang.reflect.Method;

/**
 * Carries the sound of the phone's call to and from the Mac. The Mac runs it over adb during a call
 * (CallVoice.swift), because Android lets the shell, and no app, near a call's sound. It keeps nothing:
 * the caller goes to stdout, and what comes in on stdin goes to the caller.
 *
 * Sound is 16 kHz, 16 bit, mono. stdin is frames of 641 bytes: 1 when the user is muted on the Mac, else
 * 0, then 20 ms of sound. The phone's own microphone is off all the while. Exits with 3 when there is no call;
 * with `answering` one was just answered, and it waits a moment for it.
 *
 * Built by scripts/build-call-line.sh into Resources/call-line.jar.
 */
public class CallLine {
    private static final int RATE = 16000, SOUND = 640;
    private static final int CALL_ASSISTANT = 17;      // AudioAttributes.USAGE_CALL_ASSISTANT
    private static final int CALL = AudioManager.STREAM_VOICE_CALL;
    /** The phone's call volume before it was turned down, then whether the user is muted: for `restore`, also after this program was killed. */
    private static final File STATE = new File("/data/local/tmp/andromac-call-state");

    /** When the Mac last sent a frame. It sends 50 a second, muted too. */
    private static volatile long heard;
    /** Whether the user is muted on the Mac. */
    private static volatile boolean silent;
    /** The phone has everything back. */
    private static boolean over;

    private static class Shell extends ContextWrapper {
        Shell(Context c) { super(c); }
        @Override public String getPackageName() { return "com.android.shell"; }
        @Override public String getOpPackageName() { return "com.android.shell"; }
        @Override public Context getApplicationContext() { return this; }
        @Override public AttributionSource getAttributionSource() {
            return new AttributionSource.Builder(2000).setPackageName("com.android.shell").build();
        }
    }

    private static void call(Object on, String name, Class<?> type, Object value) throws Exception {
        Method method = on.getClass().getDeclaredMethod(name, type);
        method.setAccessible(true);
        method.invoke(on, value);
    }

    private static AudioFormat format(int channel) {
        return new AudioFormat.Builder().setSampleRate(RATE).setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(channel).build();
    }

    private static final int WAITS = 4 * SOUND;        // 80 ms: more is a delay that stays

    /** Android's own way into a call first, then two ways that phones without it may still have. */
    private static AudioTrack toCaller(Context context, AudioDeviceInfo line) throws Exception {
        Exception refused = null;
        for (int way = 0; way < 3; way++) {
            try {
                AudioAttributes.Builder about = new AudioAttributes.Builder().setContentType(AudioAttributes.CONTENT_TYPE_SPEECH);
                if (way < 2) call(about, "setSystemUsage", int.class, CALL_ASSISTANT); else about.setUsage(AudioAttributes.USAGE_MEDIA);
                AudioTrack.Builder builder = new AudioTrack.Builder().setAudioAttributes(about.build()).setAudioFormat(format(AudioFormat.CHANNEL_OUT_MONO));
                if (Build.VERSION.SDK_INT >= 34) builder.setContext(context);
                if (way == 0) call(builder, "setCallRedirectionMode", int.class, 1);
                AudioTrack track = builder.build();
                // Anywhere but the call it would come out of the phone's speaker.
                if (way > 0 && (line == null || !track.setPreferredDevice(line))) { track.release(); throw new IOException("no call line"); }
                track.setBufferSizeInFrames(WAITS / 2);
                track.play();
                return track;
            } catch (Exception e) { refused = e; }
        }
        throw refused;
    }

    private static AudioRecord fromCaller(Context context) throws Exception {
        AudioAttributes.Builder about = new AudioAttributes.Builder();
        call(about, "setInternalCapturePreset", int.class, MediaRecorder.AudioSource.VOICE_DOWNLINK);
        AudioRecord.Builder builder = new AudioRecord.Builder().setContext(context).setAudioFormat(format(AudioFormat.CHANNEL_IN_MONO));
        call(builder, "setAudioAttributes", AudioAttributes.class, about.build());
        return builder.build();
    }

    private static void write(int volume, boolean muted) throws IOException {
        try (FileOutputStream out = new FileOutputStream(STATE)) { out.write(new byte[] {(byte) volume, (byte) (muted ? 1 : 0)}); }
    }

    /** The caller is heard on the Mac alone. The lowest volume is still heard, so it is muted; as low as it goes where that fails. */
    private static void silence(AudioManager audio) {
        audio.adjustStreamVolume(CALL, AudioManager.ADJUST_MUTE, 0);
        if (!audio.isStreamMute(CALL)) audio.setStreamVolume(CALL, audio.getStreamMinVolume(CALL), 0);
    }

    /** The call is on the Mac, so the phone's own microphone and sound go off. */
    private static int takeOver(AudioManager audio) throws IOException {
        // Left muted by a program that Android ended.
        if (audio.isStreamMute(CALL)) audio.adjustStreamVolume(CALL, AudioManager.ADJUST_UNMUTE, 0);
        int volume = audio.getStreamVolume(CALL);
        boolean muted = audio.isMicrophoneMute();
        // Left by a program that Android ended: the volume is still the one it turned down.
        if (volume == audio.getStreamMinVolume(CALL) && STATE.exists()) try (FileInputStream in = new FileInputStream(STATE)) { volume = Math.max(in.read(), 1); muted = in.read() == 1; }
        write(volume, muted);
        audio.setMicrophoneMute(true);
        silence(audio);
        return volume;
    }

    /**
     * Android turns the microphone on when a second call is answered, and a call that is silent up to half the volume when it is
     * dialled or picked up: off again, both. False when the phone has its own volume back: the app took the call back as its link
     * dropped. Off again then, all would stay off if Android now ends this program with adb.
     */
    private static synchronized boolean hold(AudioManager audio, int volume) throws IOException {
        boolean open = !audio.isMicrophoneMute();
        boolean loud = !audio.isStreamMute(CALL) && audio.getStreamVolume(CALL) > audio.getStreamMinVolume(CALL);
        if (over || !open && !loud) return true;
        if (loud && (open || silent) && audio.getStreamVolume(CALL) == volume) return false;
        write(volume, silent);
        audio.setMicrophoneMute(true);
        if (loud) { audio.setStreamVolume(CALL, volume, 0); silence(audio); }
        return true;
    }

    private static synchronized void restore(AudioManager audio) {
        over = true;
        if (!STATE.exists()) return;                           // nothing was changed, or it is all back
        int volume = 0;
        boolean muted = false;
        try (FileInputStream in = new FileInputStream(STATE)) { volume = in.read(); muted = in.read() == 1; }
        catch (IOException e) { System.err.println(e); }
        // Who is muted stays muted when the call goes back to the phone, and only as long as it lasts.
        audio.setMicrophoneMute(muted && audio.getMode() == AudioManager.MODE_IN_CALL);
        if (audio.isStreamMute(CALL)) audio.adjustStreamVolume(CALL, AudioManager.ADJUST_UNMUTE, 0);
        // Unless it was changed on the phone in the meantime.
        if (volume > 0 && audio.getStreamVolume(CALL) == audio.getStreamMinVolume(CALL)) audio.setStreamVolume(CALL, volume, 0);
        STATE.delete();                                        // last: Android may end this halfway
    }

    public static void main(String[] args) throws Exception {
        Looper.prepareMainLooper();
        Class<?> app = Class.forName("android.app.ActivityThread");
        Context context = new Shell((Context) app.getMethod("getSystemContext").invoke(app.getMethod("systemMain").invoke(null)));
        AudioManager audio = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
        if (args.length > 0 && args[0].equals("restore")) { restore(audio); System.exit(0); }
        if (args.length > 0) for (int i = 0; i < 250 && audio.getMode() < AudioManager.MODE_IN_CALL; i++) Thread.sleep(20);
        // 4: a call of an app, whose sound Android gives to nobody else.
        if (audio.getMode() == AudioManager.MODE_IN_COMMUNICATION) System.exit(4);
        if (audio.getMode() != AudioManager.MODE_IN_CALL) System.exit(3);

        AudioDeviceInfo line = null;
        for (AudioDeviceInfo device : audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS)) if (device.getType() == AudioDeviceInfo.TYPE_TELEPHONY) line = device;
        int status = 0;
        try {
            AudioTrack track = toCaller(context, line);
            AudioRecord record = fromCaller(context);
            record.startRecording();
            heard = System.nanoTime();
            int volume = takeOver(audio);
            // A Mac that sleeps or left the network ends nothing: adb would notice only minutes later.
            Thread watching = new Thread(() -> {
                while (System.nanoTime() - heard < 5_000_000_000L) try { Thread.sleep(500); } catch (InterruptedException e) { break; }
                restore(audio);
                System.exit(1);
            });
            watching.setDaemon(true);
            watching.start();
            Thread speaking = new Thread(() -> {
                byte[] frame = new byte[1 + SOUND];
                int muted = -1;
                try {
                    DataInputStream in = new DataInputStream(new BufferedInputStream(System.in, 1 << 16));
                    while (true) {
                        in.readFully(frame);
                        heard = System.nanoTime();
                        if (frame[0] != muted) { muted = frame[0]; silent = muted == 1; write(volume, muted == 1); }
                        // After a pause of the network the late sound is dropped, so that the delay does not stay.
                        if (in.available() > 4 * frame.length) continue;
                        track.write(frame, 1, SOUND);
                    }
                } catch (IOException e) {                      // the Mac hung up its end
                    restore(audio);
                    System.exit(0);
                }
            });
            speaking.setDaemon(true);
            speaking.start();
            FileOutputStream out = new FileOutputStream(FileDescriptor.out);
            byte[] sound = new byte[SOUND];
            for (int count = 1; ; count++) {
                int read = record.read(sound, 0, SOUND);
                if (read <= 0) throw new IOException("read " + read);
                out.write(sound, 0, read);
                if (count % 25 != 0) continue;
                if (audio.getMode() != AudioManager.MODE_IN_CALL || !hold(audio, volume)) break;
            }
        } catch (Exception e) {
            System.err.println(e.getCause() != null ? e.getCause() : e);
            status = 1;
        }
        restore(audio);
        System.exit(status);
    }
}
