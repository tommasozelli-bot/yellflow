# Install Yell Flow with Claude

This page is written for **Claude**. If a person gave you this link and asked you to
install Yell Flow for them, follow it from top to bottom. (A human who prefers to do it by
hand: the short version is in the [README](README.md#install).)

## What you are installing

Yell Flow is a small menu-bar app for macOS: tap the **Right Option (⌥)** key, speak, tap
again, and the words are typed where the cursor is. Speech recognition runs on the Mac
itself; no audio or text is sent anywhere. The source is this repository (MIT license).

The person received a zip from a friend who built the app from this source. Two facts to
tell them plainly before you start:

- The app is **not notarized by Apple**. It is signed with the builder's own local
  certificate, so macOS will refuse to open a downloaded copy until the person allows it
  (step 5).
- It needs three macOS permissions that **only the person can grant**, by hand, in System
  Settings (step 7).

## How to work

- Talk to the person in their language, in short messages, one step at a time.
- Say what you are about to do before you do it. Ask and wait for a yes before replacing
  an older copy (step 4), before step 5, and before reading their history (step 9).
- Nothing here needs `sudo`. Do not use it.
- Never try to grant a permission yourself, edit the privacy database, or click "Allow"
  for the person.
- If a check below fails, stop and tell the person what you saw. Do not work around it.
- If you cannot run commands on their Mac (you are in a chat without a shell), give them
  the same steps to do by hand, one at a time, and wait for each answer.

## Builds

| Build | File | Size | SHA-256 |
|---|---|---|---|
| 2.5, Parakeet only | `Yell Flow (Parakeet).zip` | 713 MB | `64f966cdfcac60013a5f1a284d89c6e0b96c8c867a9257852aa388eac12afbf2` |

## Steps

### 1. Check the Mac

```bash
sw_vers -productVersion; uname -m; df -h ~ | tail -1
```

Needs macOS 13.3 or later and about 2 GB free. Apple Silicon (`arm64`) is recommended;
an Intel Mac (`x86_64`) works but is slower.

### 2. Find the zip

It usually is in Downloads (when it came through WhatsApp, the person has to save it
there first).

```bash
ls -t ~/Downloads/Yell\ Flow*.zip 2>/dev/null | head -3
```

If nothing shows up, ask the person where they saved it. If there are several, take the
newest and use its real path in the commands below. Do not download the app from
anywhere else.

### 3. Check that it is the file that was sent

```bash
shasum -a 256 "$HOME/Downloads/Yell Flow (Parakeet).zip"
```

The result must be one of the SHA-256 values in the table above. If it is not, stop: tell
the person the file does not match any known build and that they should ask the sender.

### 4. Unpack and copy to Applications

Use `ditto`, not `unzip`: it keeps the signatures and the links inside the app intact.

```bash
TMP=$(mktemp -d) && ditto -x -k "$HOME/Downloads/Yell Flow (Parakeet).zip" "$TMP" && ls "$TMP/Yell Flow"
```

The zip holds one folder, `Yell Flow`, and you should see `README.txt` and `Yell Flow.app`
in it. If `/Applications/Yell Flow.app` already exists, ask the person before replacing
it; then quit it and move it to the Trash (their history and vocabulary live in
`~/Library/Application Support/YellFlow` and are not touched):

```bash
pkill -x YellFlow; [ -d "/Applications/Yell Flow.app" ] && mv "/Applications/Yell Flow.app" "$HOME/.Trash/Yell Flow (old $(date +%s)).app"
```

Then copy the new one and check its signature:

```bash
ditto "$TMP/Yell Flow/Yell Flow.app" "/Applications/Yell Flow.app" && codesign --verify --deep "/Applications/Yell Flow.app" && echo SIGNATURE-OK
```

### 5. Let macOS open it (ask first)

A copy that arrived through a browser or a chat app carries a quarantine mark, and macOS
blocks an app that is not notarized. Check:

```bash
xattr -p com.apple.quarantine "/Applications/Yell Flow.app" 2>/dev/null || echo NO-QUARANTINE
```

If it prints `NO-QUARANTINE`, skip to step 6. Otherwise explain to the person that this
is the "Apple could not verify this app" block, that it is expected for an app a friend
built, and ask which way they prefer:

- **You remove the mark**, only after they say yes:

  ```bash
  xattr -dr com.apple.quarantine "/Applications/Yell Flow.app"
  ```

- **They do it by hand**: open the app once (macOS refuses), then **System Settings →
  Privacy & Security**, scroll down, **Open Anyway** next to Yell Flow.

### 6. Check that it runs on this Mac

Two checks that need no permission. The first tests the text rules, the second makes the
Mac read a sentence aloud into a file and transcribes it with the real engine.

```bash
APP="/Applications/Yell Flow.app/Contents"; "$APP/MacOS/YellFlow" --self-check | tail -1
```

Expected: the last line is `SELF-CHECK: OK` (the lines above it are the app's own log).

```bash
APP="/Applications/Yell Flow.app/Contents"; T=$(mktemp -d); say -o "$T/test.aiff" "This is a test. Dictation is installed and it works." && "$APP/MacOS/YellFlow" --model "$APP/Resources/parakeet-model.gguf" --wav "$T/test.aiff" --lang en
```

Expected: a `Transcript:` line with the sentence (a word may differ), and a `cold` and a
`warm` time. On Apple
Silicon the very first run can take 10 to 15 seconds, because macOS prepares the graphics
code once; after that it is well under a second.

### 7. Start it and grant the three permissions

```bash
open "/Applications/Yell Flow.app"
```

There is no window and no Dock icon: a **microphone icon** appears in the menu bar, top
right. Clicking it opens the widget, which shows a button for every permission still
missing. The person grants them in **System Settings → Privacy & Security**; you can open
each pane for them:

| Permission | Why | Command |
|---|---|---|
| Microphone | to hear the voice | `open "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"` |
| Accessibility | to paste the text into other apps | `open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"` |
| Input Monitoring | for the Right ⌥ key | `open "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"` |

They switch **Yell Flow** on in each list. If it is not in a list yet, the **+** button
adds it from Applications. After all three are on, restart the app once:

```bash
pkill -x YellFlow; sleep 1; open "/Applications/Yell Flow.app"
```

### 8. First dictation

Ask the person to click in any text field (Notes is fine), **tap Right ⌥ once**, say a
sentence, and **tap Right ⌥ again**. A pill with a moving waveform shows while it listens,
and the text appears at the cursor. A quick double tap cancels a recording.

If nothing happens, the log says why:

```bash
tail -20 "$HOME/Library/Application Support/YellFlow/yellflow.log"
```

`accessibility trusted: false` or `input-monitoring requested: false` means that
permission is still off (or the app was not restarted after granting it).

### 9. Teach it their words

Accuracy on names depends on two plain-text files, created on the first launch and read
again at every dictation (no restart):

```
~/Library/Application Support/YellFlow/vocabulary.txt     one name or term per line
~/Library/Application Support/YellFlow/corrections.txt    one rule per line:  wrong => right
```

Ask the person for the names they dictate most: their own, their company, colleagues,
clients, products, technical terms, English words they use inside another language. Then
**append** to the files (never overwrite them):

- names and terms go in `vocabulary.txt`, spelled as they should be written (the ones
  shorter than five letters only help when they sound exactly like what was said);
- acronyms said letter by letter, and anything that keeps coming out wrong, go in
  `corrections.txt` as `what it writes => what it should write`.

After a few days of use, offer to look for the words that still come out wrong and add
rules for those. That means reading `history.json` in the same folder, which holds
everything they dictated: do it only if they say yes.

### 10. Optional: start at login

Only if the person wants it: **System Settings → General → Login Items & Extensions**,
**+** under "Open at Login", choose Yell Flow.

## When you are done, tell the person

- Tap Right ⌥ to start, tap again to stop; double tap cancels.
- The menu-bar icon holds the language (Auto, EN, IT), the history of what they dictated
  and of what they copied, and Quit.
- Everything stays on the Mac, in `~/Library/Application Support/YellFlow`: the history,
  the audio of every dictation (about 15 MB per hour of speech) and the two files above.
- To remove it: quit it, move the app to the Trash, and delete that folder if they also
  want their history gone.
- There are no automatic updates. A new version is a new zip from whoever sent this one.
