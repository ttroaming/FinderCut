# FinderCut

English | [简体中文](README.zh-CN.md)

Cut files with `⌘X` and move them with `⌘V` in the macOS Finder. A small native menu bar app with no third-party dependencies.

| Keys | In Finder |
|---|---|
| `⌘X` then `⌘V` | Cut and paste: the files move |
| `⌘C` then `⌘V` | Copy and paste, same as always |

The scissors in the menu bar turn into a filled circle once files are cut. Nothing moves until you paste. While you rename a file or type in the search field, `⌘X` still cuts text.

## Install
Requires macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`). So far it has only been used on macOS 27 with Apple silicon.

```bash
git clone https://github.com/ttroaming/FinderCut.git
cd FinderCut
./build.sh
./install.sh
```

The first build takes about a minute. `install.sh` puts the app (named 剪切助手) in Applications, resets its previous permission and opens it.

Then turn on 剪切助手 in System Settings → Privacy & Security → Accessibility (called Device Control and Data Access on macOS 27). It is ready when the menu bar icon changes from a warning sign to scissors.

The app is ad-hoc signed, so **you need to grant the permission again after every rebuild and install**.

## How it works
Finder can already move copied files with `⌥⌘V`; it just has no cut. FinderCut turns `⌘X` into Copy and remembers that it was a cut, so the next `⌘V` performs Move Item Here. If rewriting the keystroke has no effect, it presses the matching Finder menu item instead. Finder always does the actual move.

## Limitations
- Cut files are not dimmed.
- Open the destination folder before pasting; pasting onto a selected folder does not work.
- Keys are matched by QWERTY position, so layouts such as Dvorak are not supported.
- The menu is in Chinese only.

## Privacy
No network access. It checks whether the clipboard holds files but never reads the contents. It only handles `⌘X`, `⌘C` and `⌘V` in Finder; other keys pass through and are not recorded.

A diagnostic log at `~/Library/Logs/FinderCut.log` records how those shortcuts were handled, without file names. It is cleared at every launch.

## Credits
Inspired by [Command X](https://sindresorhus.com/command-x) by Sindre Sorhus. This is an independent implementation and is not affiliated with it.

## License
[MIT](LICENSE)
