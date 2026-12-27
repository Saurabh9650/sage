# Sage

A voice assistant that works your Mac for you. Say what you want in English, Hindi or Hinglish, and Sage opens apps, clicks, types, scrolls and answers.

### [Download Sage for Mac](https://github.com/Saurabh9650/sage/releases/latest/download/Sage.dmg)

![Sage](docs/sage.png)

## What you need

- A Mac with Apple silicon (M1 or newer) and macOS 26 or later
- About 6 GB of free space

That is all. **Sage is free: no account, no subscription, no limits.** It thinks with an open AI model that runs on your own Mac.

## Set up

1. **Install Sage.** Open `Sage.dmg` and drag Sage into Applications.
2. **Open it the first time.** macOS will say it could not check Sage, because the app is not notarised by Apple. Close that message, go to System Settings > Privacy & Security, scroll down and click **Open Anyway**. You only do this once per download.
3. **Allow three permissions** when Sage asks: Microphone, Accessibility and Screen Recording. If macOS asks you to quit and reopen Sage, do so.
4. **Press Download** on the "Free brain" card. This is a 2.7 GB download that you do once. If it stops, it carries on from where it was. Sage tells you when it is ready.

**Updating from version 1.0?** Drag the new Sage over the old one. If clicking or typing no longer works, open System Settings > Privacy & Security, remove Sage from Accessibility and Screen Recording, then allow it again.

## Free or Claude

You choose what Sage thinks with in its Settings.

| | Free (default) | Claude |
| --- | --- | --- |
| Cost | Nothing | Your own paid Claude plan |
| Set-up | One 2.7 GB download | [Claude Code](https://claude.com/claude-code), installed and signed in |
| Privacy | What you say and what is on your screen stay on your Mac | Your words and screen go to Claude |
| Good at | Opening apps and sites, searching, notes, timers, reminders, Mac controls, questions about what is on screen | All of that, plus longer jobs with many steps |
| Limits | Can misunderstand, struggles with long jobs, cannot see pictures, does not know recent news | Counts towards your Claude usage |

If Claude Code is already on your Mac, Sage starts with Claude. You can switch to Free at any time.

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
- With the free brain, nothing you say or have on screen is sent to an AI company. Websites Sage opens for you still see your visit, as usual.
- With Claude, Sage sends your words, the names of what is on the front window and sometimes a picture of the screen to Claude, through your own account. Close anything private first.
- Sage is told never to type passwords, card numbers or one-time codes.

## Build it yourself

You need Xcode. This fetches the voice engine, builds Sage and installs it:

```
git clone https://github.com/Saurabh9650/sage.git
cd sage
./build.sh
```

## Licences

Sage's code is under the [MIT licence](LICENSE). The voice is [Supertonic 3](https://huggingface.co/Supertone/supertonic-3) by Supertone, under the [OpenRAIL-M licence](Engine/model/SUPERTONIC-LICENSE). By using Sage you agree to its use restrictions (paragraph 5 and Attachment A), which include not impersonating people and not passing generated speech off as human. The free brain is [Qwen3.5 4B](https://huggingface.co/Qwen/Qwen3.5-4B) by Alibaba Cloud, under the [Apache 2.0 licence](Engine/QWEN-LICENSE), run by [llama.cpp](https://github.com/ggml-org/llama.cpp) under the MIT licence. The voice runs on [ONNX Runtime](https://onnxruntime.ai) by Microsoft, under the [MIT licence](Engine/ONNXRUNTIME-LICENSE).

Sage is an independent project. It is not made or endorsed by Anthropic, Apple or Alibaba.

Made by [Saurabh Yadav](https://saurabhyadav.design)
