---
name: ugc-video-producer
description: >-
  Produce a complete AI UGC ad end to end from ONE prompt: take a script (or write one from the product), plus a product image / start frame, generate every scene through a connected video-generation MCP (Higgsfield or kie.ai), QC each generated clip with the video-analyzer skill and automatically regenerate failed takes, then trim, stitch, caption, and export a finished ready-to-post ad. Use this skill whenever the user wants a UGC ad, product video, AI avatar ad, faceless video, TikTok/Reels/Shorts ad, or says anything like "make me an ad for this product," "generate a UGC video," "turn this script into a video," or hands over a script and a start frame — even if they never say the words "UGC" or "edit."
---

UGC Video Producer — One Prompt, Finished Ad

The pipeline:
```
script + start frame → scene breakdown → generate (MCP) → QC (analyzer)
     → regenerate fails → trim + stitch (FFmpeg) → captions → export → final QC
```
The whole point is ONE user prompt in, finished ad out. Confirm the plan in a single message, then run every stage without further questions unless something fails in a way you cannot fix or a cost limit is hit.
Never delete or overwrite generated masters or user inputs.

Prerequisites — check before starting
1. FFmpeg: `ffmpeg -version` (install: `brew install ffmpeg`).
2. A video-generation MCP: Higgsfield or kie.ai must be connected. Check the available tools (search deferred tools if needed). If neither is connected, tell the user to connect one and stop.
3. QC eyes — either of: the Higgsfield MCP's native video analysis tools (`video_analysis_create` / `video_analysis_status`, zero extra setup), or the video-analyzer Gemini skill (needs `GEMINI_API_KEY`). Prefer Higgsfield's when that MCP is connected. If neither exists, warn that clips can't be auto-checked and get the user's OK before proceeding blind.
4. ai-video-captions server (captions): https://github.com/nicolaigaina/ai-video-captions — set up in Stage 6 via the NATIVE run (Python 3.11+, Node 20+, ffmpeg; `make setup` then `make dev`). Docker is NOT used.

Project structure
One folder per ad:
```
<ad-name>/
├── inputs/       # script.md, start frame, product images, brand assets
├── generated/    # raw MCP outputs: scene_01_take1.mp4, scene_01_take2.mp4 ...
├── qc/           # analyzer report per take: scene_01_take1.md ...
├── plan/         # scene_plan.json, assembly_plan.json
├── renders/      # normalized segments + rough_cut.mp4, v2.mp4 ... (never deleted)
├── captions/     # caption job metadata
└── output/       # <ad-name>_final.mp4
```

Stage 1 — Intake: ask for the two required inputs FIRST
This skill requires exactly two things from the user before anything else:
1. The start frame — an image of the creator/avatar (ideally holding or near the product) that anchors the whole ad. This image is the visual ground truth for character and setting.
2. The full script — every word that will be spoken across the whole ad, start to finish.
On invocation, if either is missing, ask for BOTH in one short message ("Drop in your start frame image and paste your full script and I'll take it from there."). Do not write the script for them and do not generate anything until both are in hand. If they only have a product and no script, offer to draft one — but get their approval on it before it becomes "the script."
Optional extras to accept if offered (never block on them): product URL (fetch it for the exact label/brand text — needed for QC), aspect ratio (default 9:16, 1080x1920), caption style (default hormozi).
Then send ONE confirmation message: the script segmented into clips (Stage 2 output), the locked character/setting description read off the start frame, aspect ratio, caption style, which MCP/model will generate, and the estimated cost (Gemini Omni via kie.ai: 10s 720p/1080p clip ≈ $0.63, 4K ≈ $1.05 — estimate clip count × per-clip price × a 1.5x takes buffer, and mention that failed-take regenerations are what the buffer covers). After the user says go, do not ask again except for the stop-conditions in the Rules.

Stage 2 — Segment the script into 10-second Omni clips
The generation target is Gemini Omni (Omni Flash), which produces clips of up to 10 seconds with native synchronized speech. The entire segmentation exists to serve one goal: when the clips are stitched back to back, the speech must flow as one continuous take.
Segmentation rules:
* Natural speaking pace is ~2.3–2.6 words/second, so each segment holds at most ~22 words (safe budget for a 10s clip — never cram; a rushed line sounds like AI slop). Aim for 8–9.5s of speech per clip so there's no risk of the model truncating the line.
* Cut ONLY at sentence or clause boundaries. Never split mid-sentence in a way that forces the next clip to open mid-thought with weird intonation. If a sentence won't fit, move the whole sentence to the next segment, even if that leaves the current clip at 6–7s.
* Each segment's first word is spoken at the very start of its clip. Every generation prompt must state this explicitly (e.g. "The creator begins speaking immediately as the clip starts, with no pause or lead-in: '<segment text>'"). Dead air at a clip head is the #1 cause of choppy stitches; whatever slips through gets trimmed in Stage 5.
* The last word of each segment should land near the clip's end, not 3 seconds before it — pick word counts so speech fills the clip.
* Segment 1 is the hook: it inherits the user's start frame as its image input and should carry the strongest visual.
Save `plan/scene_plan.json`:
```json
{
  "aspect_ratio": "9:16",
  "model": "gemini-omni-flash",
  "character": "one locked description read off the start frame: age range, look, outfit, energy",
  "setting": "one locked description read off the start frame: room, lighting, camera framing",
  "segments": [
    {
      "segment": 1,
      "line": "exact words spoken in this clip (≤22 words, complete sentences)",
      "word_count": 19,
      "est_speech_s": 8.0,
      "visual": "action + product placement for this clip",
      "camera": "e.g. handheld selfie, chest-up",
      "speech_starts_at_zero": true
    }
  ]
}
```
Continuity is the #1 failure mode of AI UGC. The `character` and `setting` blocks are derived from the start frame, written ONCE, and injected verbatim into every segment's generation prompt. Never paraphrase them between segments — paraphrasing is how the creator's shirt changes color in clip 3.

Stage 3 — Generate each segment with Gemini Omni via MCP
Target model: Gemini Omni (Omni Flash) — 10s clips, native synchronized speech, ~$1 per clip. Detect which connected MCP exposes it and load its tool definitions before calling — never guess parameter names.
* Higgsfield route: run `models_explore` to find the Gemini Omni / Omni Flash model ID, then `generate_video` with that model. Check `get_workflow_instructions` first — if a bundled UGC/ads workflow exists, follow it over improvising.
* kie.ai route (preferred for Omni) — via the felores kie MCP server (https://github.com/felores/kie-cli-mcp, npm `@felores/kie-ai-mcp-server`): first check the tool list (or run `kie-cli --help` if the CLI is installed) for a Gemini Omni / `gemini_omni` video tool — the catalog updates frequently.
   * Omni tool exists → use it per segment (prompt, image input, aspect ratio, 10s duration), then `wait_for_task` to block until the result URLs return. For long video jobs the MCP client should have `resetTimeoutOnProgress` enabled with a generous `maxTotalTimeout`, or the call gets cut off mid-generation — tell the user if timeouts occur.
   * No Omni tool yet → call kie's REST API directly with the same `KIE_AI_API_KEY`: fetch the current endpoint + schema from https://docs.kie.ai and the gemini-omni-video model page's API tab (do not guess field names — kie's newer models use a unified createTask → poll → download pattern), submit each segment (model `gemini-omni-video`, 10s, 720p/1080p), poll, download.
   * Supporting tools from this server: `nano_banana_image` for start-frame generation/edits, `veo3_generate_video` as the fallback video model (native speech from a quoted line; 16:9 / 9:16), `get_task_status` / `list_tasks` for tracking (always enabled).
   * If the user is configuring the server fresh, suggest `KIE_AI_ENABLED_TOOLS` with only the tools this pipeline needs, to keep context lean.
* If neither MCP exposes Omni, tell the user which models ARE available and confirm the fallback before spending money.
Per-segment generation prompt = character block (verbatim) + setting block (verbatim) + segment `visual` + `camera` + the speech instruction:
"The creator begins speaking immediately as the clip starts, with no pause, breath, or lead-in, and speaks continuously: '<segment line>'. The final word lands near the end of the clip."
Image input per segment:
* Segment 1: the user's start frame.
* Segments 2+: extract the previous locked take's final frame — `ffmpeg -sseof -0.1 -i prev.mp4 -frames:v 1 last.png` — and use it as the image input, so each clip visually continues where the last ended. If the MCP exposes Omni's conversational chaining (`previous_interaction_id` or equivalent), prefer it: chain each segment off the prior interaction so Omni itself carries the character, outfit, lighting, and room forward.
Generate segments sequentially (each depends on the previous one's final frame / interaction). Download every result to `generated/scene_NN_takeK.mp4`.

Stage 4 — QC gate (the eyes)
After EVERY generation, watch the clip with whichever QC engine is available, preferring in this order:
1. Higgsfield native video analysis (if the Higgsfield MCP is connected): `video_analysis_create` on the clip, then poll `video_analysis_status` until the report is ready. No extra setup or API key needed.
2. The video-analyzer skill (Gemini): if installed and a `GEMINI_API_KEY` is set.
If neither is available, warn the user that clips can't be auto-checked and get their OK before proceeding blind.
Whichever engine runs, give it this QC prompt:
"QC this AI-generated ad clip. Script line for this segment: '<line>'. Product/brand text that must appear correctly: '<exact label text>'. Check for: warped or extra fingers/limbs, garbled or misspelled on-screen or label text, lip-sync drift, face/product morphing between frames, spoken words that differ from the script line, abrupt visual glitches, dead frames. Also report the exact timestamp the FIRST word is spoken and whether the full line finishes before the clip ends. List every defect with a timestamp, or state PASS."
Speech-timing verdicts from the report:
* First word later than 0.5s in → not a regeneration failure by itself; note the lead-in so Stage 5 trims it precisely.
* Line truncated / final words cut off → FAIL, regenerate (shorten the delivery instruction or move a clause to the next segment).
Save the report to `qc/scene_NN_takeK.md`.
* PASS → lock the take, record it in `plan/assembly_plan.json`, next scene.
* FAIL → rewrite the generation prompt to target the specific defect ("label must read exactly 'X'", "keep both hands below frame", "creator faces camera the entire clip") and regenerate. Max 3 takes per scene; after 3, lock the best take, note the residual flaw to the user in the final summary, and continue.
This gate is what separates a finished ad from AI slop — never skip it when the analyzer is available.

Stage 5 — Trim, normalize, stitch
AI clips arrive with dead padding (motionless or silent lead-in/out) and mismatched encodes. Three sub-steps, scripted in Python saved to the project (so re-runs are one command):
1. Trim each locked take's leading/trailing dead air. Detect with `ffmpeg -af silencedetect=n=-35dB:d=0.4` (and the QC report's observations); keep ~0.15s of natural padding at each end. Never cut into speech.
2. Normalize every take to identical specs or the concat will glitch:
```bash
ffmpeg -y -ss <in> -to <out> -i generated/scene_NN_takeK.mp4 \
  -vf "scale=1080:1920:force_original_aspect_ratio=decrease,pad=1080:1920:(ow-iw)/2:(oh-ih)/2,fps=30" \
  -c:v libx264 -preset veryfast -crf 18 -c:a aac -ar 48000 -b:a 192k \
  -avoid_negative_ts make_zero renders/seg_NN.mp4
```
(Swap 1080:1920 to match the chosen aspect ratio.)
3. Stitch in scene order:
```bash
printf "file 'seg_%02d.mp4'\n" ... > renders/concat.txt
ffmpeg -y -f concat -safe 0 -i renders/concat.txt -c copy renders/rough_cut.mp4
```
Re-encode when cutting (`-c copy` only for the final concat — stream copy at arbitrary timestamps snaps to keyframes and ruins cuts). Report the final duration. Number every render (`rough_cut.mp4`, `v2.mp4`, ...).

Stage 6 — Captions (ai-video-captions server, NATIVE run — no Docker)
The server transcribes the video itself with faster-whisper, so always send the FINAL stitched cut — no timestamp bookkeeping needed.
One-time setup if not running (native, no Docker):
```bash
git clone https://github.com/nicolaigaina/ai-video-captions.git
cd ai-video-captions
make setup      # Python 3.11+ venv + faster-whisper + Node 20+ frontend deps
make dev        # backend API :5000, frontend UI :3000 — run in the background
curl -s http://localhost:5000/api/health
```
Requirements: Python 3.11+, Node.js 20+, FFmpeg (all already verified in setup). First caption job downloads the default faster-whisper `base` model (~a few hundred MB) — one-time. Health check fails → confirm `make dev` is still running and the three deps are present, then retry. Do NOT fall back to Docker.
Styles: hormozi, mrbeast, karaoke, minimal, bounce, classic. Default hormozi for UGC ads unless the user chose otherwise in Stage 1. Drive the REST API:
```bash
curl -s -X POST http://localhost:5000/api/process \
  -F "video=@renders/vN.mp4" -F "style=hormozi" | tee captions/job.json
curl -s http://localhost:5000/api/status/<jobId>          # poll every ~5s
curl -s -o renders/vN_captioned.mp4 http://localhost:5000/api/download/<jobId>
```
If field names differ, read `docs/API.md` in the repo and adapt. For position/style tweaks, the web UI at http://localhost:3000 has a live phone preview — mention it, or re-submit with a different style.

Stage 7 — Export + final QC
Copy the approved render to `output/<ad-name>_final.mp4` (and the user's Downloads folder on desktop). Keep the whole project folder intact for revisions.
Run the QC engine (Higgsfield video analysis or the video-analyzer skill — same preference order as Stage 4) once on the export:
"Review this finished UGC ad end to end: clipped words at scene boundaries, jarring transitions, continuity breaks (creator/outfit/setting changes between scenes), audio pops, caption/voice desync, garbled text, visual glitches. List issues with timestamps, or state the ad is clean."
Then deliver the final summary in one message: final duration, scene count, takes generated vs. used, QC issues fixed, residual flaws (if any), and the output path.

Stage 8 — Revision loop
Map user feedback to the smallest possible re-run — never regenerate the whole ad:
* "redo scene N" / "scene N looks off" → Stage 3 for that scene only, through QC, swap the take in the assembly plan, re-normalize that segment, re-concat, re-caption.
* "change the hook line" → rewrite scene 1's `line`, regenerate scene 1, reassemble.
* "different caption style" → re-submit the existing cut to the captions server with the new style. No regeneration.
* "make it shorter" → drop or tighten scenes in the assembly plan, re-concat, re-caption. No regeneration.
* "trim scene N's start/end" → adjust that segment's in/out points, re-render that segment only, re-concat.
Background music is out of scope — suggest CapCut, or the user can extend this skill with a music stage later.

Rules
* ONE plan confirmation, then autonomous execution. Stop and ask only if: a scene fails QC after 3 takes AND the flaw is severe (unreadable product name, wrong words spoken), estimated cost would be exceeded by more than ~25%, or a required tool/server is unavailable.
* Never exceed 3 generation takes per scene without asking.
* Character and setting blocks are injected verbatim into every scene prompt — never paraphrased.
* Never delete generated masters, numbered renders, or user inputs.
* `-c copy` only for the final concat; all cutting re-encodes.
* The captions server runs natively (`make dev`), never via Docker.
* Always end with the final summary message (duration, takes used, QC results, output path).
