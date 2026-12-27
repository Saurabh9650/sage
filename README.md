# Sage

A voice assistant that works your Mac for you. Say what you want in English, Hindi or Hinglish, and Sage opens apps, clicks, types, scrolls and answers.

### [Download Sage for Mac](https://github.com/Saurabh9650/sage/releases/latest/download/Sage.dmg)

![Sage](docs/sage.png)

## What you need

- A Mac with Apple silicon (M1 or newer) and macOS 26 or later
- [Claude Code](https://claude.com/claude-code), installed and signed in. It is what Sage thinks with.

Sage itself is free. Claude Code is made by Anthropic and needs a paid Claude plan or a Claude Console account; the free Claude plan does not include it. What you ask Sage counts towards your own Claude usage.

## Set up

1. **Install Claude Code.** Open Terminal and run:
   ```
   curl -fsSL https://claude.ai/install.sh | bash
   ```
   Then run `claude` once and sign in.
2. **Install Sage.** Open `Sage.dmg` and drag Sage into Applications.
3. **Open it the first time.** macOS will say it could not check Sage, because the app is not notarised by Apple. Close that message, go to System Settings > Privacy & Security, scroll down and click **Open Anyway**. You only do this once per download.
4. **Allow three permissions** when Sage asks: Microphone, Accessibility and Screen Recording. If macOS asks you to quit and reopen Sage, do so.

## Use it

| Do this | What happens |
| --- | --- |
| Control + Space | Opens Sage and starts listening (Option + Space also works) |
| Command + D | Switches between voice and typing |
| Move the mouse or type | Sage pauses. Say "continue" to carry on |
| Esc twice | Stops everything |

Try: "Open Safari and search for flights to Goa", "volume 40", "Notes kholo aur likho kal gym jaana hai", "what is on my screen?"

## Please read before you use it

Sage really does control your Mac, and it can make mistakes. Stay nearby while it works.

- It asks before steps that look risky, such as sending, buying, deleting and installing. It can miss one. You can turn the questions off in Settings.
- Your voice is turned into text on your Mac, and Sage's own voice is made on your Mac.
- To carry out an order, Sage sends your words, the names of what is on the front window and sometimes a picture of the screen to Claude, through your own Claude account. Close anything private first.
- Sage is told never to type passwords, card numbers or one-time codes.

## Build it yourself

You need Xcode. This fetches the voice engine, builds Sage and installs it:

```
git clone https://github.com/Saurabh9650/sage.git
cd sage
./build.sh
```

## Licences

Sage's code is under the [MIT licence](LICENSE). The voice is [Supertonic 3](https://huggingface.co/Supertone/supertonic-3) by Supertone, under the [OpenRAIL-M licence](Engine/model/SUPERTONIC-LICENSE). By using Sage you agree to its use restrictions (paragraph 5 and Attachment A), which include not impersonating people and not passing generated speech off as human. The voice runs on [ONNX Runtime](https://onnxruntime.ai) by Microsoft, under the [MIT licence](Engine/ONNXRUNTIME-LICENSE).

Sage is an independent project. It is not made or endorsed by Anthropic or Apple.

Made by [Saurabh Yadav](https://saurabhyadav.design)
