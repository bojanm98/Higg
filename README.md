# Higg

## Video Intelligence

This repo includes the **video-intelligence** Claude Code skill
(`.claude/skills/video-intelligence`), which lets Claude watch and analyze any
local video using Gemini's native video understanding.

### One-time setup

1. Create a Gemini API key at <https://aistudio.google.com/apikey>.
2. Make it available as the `GEMINI_API_KEY` environment variable:
   - **Claude Code on the web:** add `GEMINI_API_KEY` in your environment's
     settings (Environment → Environment variables), then start a new session.
   - **Local Mac:** run
     `echo 'export GEMINI_API_KEY="YOUR_KEY"' >> ~/.zshrc && source ~/.zshrc`.

Python dependencies (`google-genai`) are installed automatically in web
sessions by the SessionStart hook in `.claude/hooks/session-start.sh`.
Locally, run `python3 -m pip install -r .claude/skills/video-intelligence/requirements.txt` once.

### Usage

Attach or reference any video (MP4/MOV/WebM/AVI/MPEG/MPG/FLV/WMV/3GPP/3GP) and ask:

> Use the video-intelligence skill to watch and analyze this video. Give me a
> clear summary and timestamped breakdown of everything important.

Options: `--mode general|creative|repurpose`, `--prompt "..."`,
`--fps N` (use 2+ for fast cuts or small text), `--model <gemini-model>`,
`--timeout <seconds>`, `--keep-upload`.

The skill sends only the selected video to Gemini with your key; temporary
uploads are deleted after the report unless `--keep-upload` is passed.
