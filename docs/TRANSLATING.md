# Translating AndroMac

You do not need to write code. A language is a text file for each platform, and it can ship before
it is finished: the apps show English for whatever is not translated yet.

<!-- table -->
| Language | Android | macOS |
| --- | --- | --- |
| English | 100% | 100% |
| Türkçe (`tr`) | 100% | 100% |
<!-- /table -->

## Add a language

1. Fork the repository and run `scripts/translations.py add <code>`, for example `de` or `pt-BR`
   (Python 3, nothing to install). It creates the files below in English. To have that done for you,
   open a [translation issue](https://github.com/anilmetin0/AndroMac/issues/new?template=translation.yml).
2. Translate the values. The texts below a `TODO translate` comment count as translated once they
   differ from the English ones. When a file is done, delete its comment.
3. Run `scripts/translations.py check <code>`. It lists, for both apps, what is left and what is
   wrong. What is left may stay, what is wrong has to go.
4. Run `scripts/translations.py`. It updates the table above and the chart in the README.
5. Open a pull request, even with part of the texts. Say if you would like to keep the language up
   to date later.

No code changes: the files decide which languages the apps have, and both language pickers list the
new one by its own name.

| File | What is in it |
| --- | --- |
| `android/app/src/main/res/values-<code>/strings.xml` | the Android app. `pt-BR` is `values-pt-rBR` here |
| `macos/Resources/Localization/<code>.lproj/Localizable.strings` | the Mac app, its share menu and its widget |
| `…/<code>.lproj/InfoPlist.strings` | what macOS shows when it asks for a permission |
| `…/<code>.lproj/AppShortcuts.strings` | what people say to Siri |
| `…/<code>.lproj/Localizable.stringsdict` | Mac texts with a number, only for languages with more than two plural forms |

## Improve a language

Edit the same files on GitHub or in a fork, then open a pull request. If you work on GitHub's page
and cannot run the script, leave the table and the chart: they are updated when it is merged. To
translate a text that is not in the Android file yet, copy its line from `values/strings.xml`.

## What to keep

- The `name` of an Android string and the left side of a macOS line. They are the keys.
- Placeholders such as `%1$s`, `%d`, `%@`, `%%` and `${applicationName}`. To change their order,
  number them: `%2$@ … %1$@`. A wrong one crashes the app.
- Names: AndroMac, scrcpy, and Wireless debugging as your phone's settings call it.
- No period at the end of a title, a button or a setting's name.

Address the reader as your language's own Android and macOS do. Turkish uses the informal form.

## Apostrophes and quotes

On Android a plain `'` or `"` does not build. Write `’`, or `\'` and `\"`. On the Mac only `"` needs
the backslash.

## Plurals

`add` writes the forms your language has, such as `one`, `few`, `many` and `other` for Polish. Fill in
all of them:

```xml
<plurals name="files_received">
    <item quantity="one">%d plik odebrany</item>
    <item quantity="few">%d pliki odebrane</item>
    <item quantity="many">%d plików odebranych</item>
    <item quantity="other">%d pliku odebranego</item>
</plurals>
```

On the Mac the same forms are in `Localizable.stringsdict`, which wins over the line with the same key
in `Localizable.strings`. The Mac app has a separate text for a single file.

## See it in the apps

- Android: `android/gradlew -p android :app:installDebug`, then AndroMac > Settings > Language
  (Android 13 and later). On older versions AndroMac follows the phone's language.
- Mac: `macos/build.sh debug`, open `macos/build/AndroMac.app`, then Settings > General > Language and
  Restart.

Look for texts that are cut off. CI builds both apps and runs the same check on every pull request.

## For maintainers

The changelog, the release notes and the privacy page are in English and Turkish, and other languages
get the English ones. When one gets its own:

- `CHANGELOG.<code>.md`: Android picks it up. For the Mac add the code to `changelogURL` in
  `ReleaseInfo.swift`.
- Release notes: a `<details>` block whose `<summary>` is the language's own name.
- Privacy page: add its address to `privacyURL` in `ReleaseInfo.swift` and to `SettingsPage.kt`.

After merging a translation, run `scripts/translations.py` and commit what it changes.
