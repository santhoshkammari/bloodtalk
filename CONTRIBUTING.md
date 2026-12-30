# Contributing

Small pull requests with a test get merged fastest. The most useful things right now are in [ROADMAP.md](ROADMAP.md).
Speed reports from other processors are welcome too, even without code.

```bash
curl -fsSL https://blood-lang.org/install.sh | sh -s -- --version 0.0.22
sudo apt install libx11-dev libxext-dev libxft-dev libxinerama-dev libxi-dev
blood check && blood test
./install.sh --build     # build for your processor and install
```

- [AGENTS.md](AGENTS.md) says what each file does.
- A change to the speech code must keep the text the same, or come with word errors before and after.
- A change to the window needs a screenshot.
- Leave dictated text and recordings out of issues and tests unless they are yours to share.
- By taking part you agree to the [code of conduct](CODE_OF_CONDUCT.md).
