# clipwatch

Watch the macOS clipboard and append every copied text block — rendered through
a template — into a single file. No permissions required (it polls
`NSPasteboard.changeCount`; it does not use a global event tap).

## Build

```sh
make
```

## Run

```sh
./clipwatch              # uses ./config.json (falls back to the binary's dir)
./clipwatch --dry-run    # print what would be written, don't touch the file
./clipwatch --config ~/my-config.json
```

Stop with `Ctrl+C`.

## Config

`config.json`:

| Key          | Meaning                                                           |
| ------------ | ----------------------------------------------------------------- |
| `appendFile` | Target file (appended to). `~` is expanded. Parent dir is created.|
| `content`    | Template for each copy.                                           |
| `onlyApps`   | Bundle-id allowlist (e.g. `["org.mozilla.firefox"]`). `[]` = any. |
| `match`      | Optional regex; only write copies whose text matches.             |
| `trim`       | Trim surrounding whitespace before writing.                       |
| `minLength`  | Skip copies shorter than this many characters.                    |
| `pollMs`     | Clipboard poll interval in milliseconds.                          |

### Placeholders

`{content}` · `{app}` · `{bundle}` · `{date}` · `{time}` · `{timestamp}` ·
`{unix}` · `{seq}` · `{uuid}`

`{content}` is substituted last, so braces inside the copied text are left alone.

## Example output

```markdown
## 2026-12-01T10:22:33Z — Firefox

Some text I copied from a web page.

---

## 2026-12-01T10:25:01Z — Pages

Another snippet.

---
```

## Notes

- Non-plain-text copies are handled best-effort: plain text first, then HTML
  (tags stripped), then RTF.
- Password fields / secure input do not put data on the general pasteboard, so
  nothing is captured from them — as expected.
