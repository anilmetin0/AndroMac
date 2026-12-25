# Translating AndroMac

You do not need to write code. A language is a text file for each platform, and it can ship before
it is finished: the apps show English for whatever is not translated yet.

<!-- table -->
| Language | Android | macOS |
| --- | --- | --- |
| English | 100% | 100% |
| Türkçe (`tr`) | 100% | 100% |
<!-- /table -->

## Improve a language

Edit the files on GitHub or in a fork, then open a pull request:

- Android: `android/app/src/main/res/values-<code>/strings.xml`
- macOS: `macos/Resources/Localization/<code>.lproj/Localizable.strings`, and beside it
  `InfoPlist.strings`, what macOS shows when it asks for a permission, and `AppShortcuts.strings`,
  what people say to Siri

`scripts/translations.py missing <code>` lists the texts that are left.

## Add a language

1. Run `scripts/translations.py add <code>`, for example `de` or `pt-BR`. It creates the files in
   English and adds the language to Android's language list. To have it done for you, open a
   [translation issue](https://github.com/anilmetin0/AndroMac/issues/new?template=translation.yml).
2. Translate the values. The texts below the `TODO translate` comment count as translated once they
   differ from the English ones. When you are done, delete the comment.
3. Run `scripts/translations.py`. It updates the table above and the chart in the README.
4. Open a pull request, even with part of the texts. Say if you would like to keep the language up
   to date later.

The language pickers in both apps find the new language by themselves.

## What to keep

- The `name` of an Android string and the left side of a macOS line. They are the keys.
- Placeholders such as `%1$s`, `%d` and `%@`. Their order may change if you number them. CI
  compares them with the English text, because a wrong one crashes the app.
- Names: AndroMac, scrcpy, Wireless debugging as your phone's settings call it.
- No period at the end of a title, a button or a setting's name.

Address the reader as your language's own Android and macOS do. Turkish uses the informal form.
