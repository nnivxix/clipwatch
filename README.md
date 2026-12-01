# clipwatch

Watch the macOS clipboard and append every copied text block — rendered through
a template — into a single file. No permissions required (it polls
`NSPasteboard.changeCount`; it does not use a global event tap).

## Build

```sh
make
```

## Setup

The active config and template are intentionally untracked. Create local copies
from the example files, then edit them to taste:

```sh
cp config.json.example config.json
cp template.md.example template.md
```

## Run

```sh
./clipwatch              # uses ./config.json (falls back to the binary's dir)
./clipwatch --dry-run    # print what would be written, don't touch the file
./clipwatch --config ~/my-config.json
```

Stop with `Ctrl+C`.

## Config

`config.json` (copy it from `config.json.example`):

| Key            | Meaning                                                            |
| -------------- | ------------------------------------------------------------------ |
| `appendFile`   | Target file (appended to). `~` is expanded. Parent dir is created. |
| `templateFile` | Path to a template file (read verbatim). Relative paths resolve from the config file's directory. |
| `content`      | Inline template. Used when `templateFile` is unset or unreadable.  |
| `onlyApps`     | Bundle-id allowlist (e.g. `["org.mozilla.firefox"]`). `[]` = any.  |
| `match`        | Optional regex; only write copies whose text matches.              |
| `trim`         | Trim surrounding whitespace before writing.                        |
| `minLength`    | Skip copies shorter than this many characters.                     |
| `pollMs`       | Clipboard poll interval in milliseconds.                           |

### Template file

`templateFile` points at a file whose contents are used as the template, so you
can edit it as real Markdown instead of escaping newlines in JSON. Relative
paths resolve from the config file's directory. `template.md.example` holds the
default — copy it to `template.md` and edit that (it is gitignored):

```markdown
## {timestamp} — {app}

{content}

---
```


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
