# DragDropDo — OpenClaw Skill

OpenClaw skill that gives your AI agent file-operation superpowers via the [DragDropDo](https://dragdropdo.com) Business API.

**Supported operations:** convert, compress, merge, zip, lock PDF, unlock PDF, reset PDF password.

## Prerequisites

- [OpenClaw](https://openclaws.io/) installed and running
- A DragDropDo API key — get one at [dragdropdo.com](https://dragdropdo.com)
- `curl` and `jq` on your PATH

## Install

### Option A — Copy into your OpenClaw skills directory

```bash
cp -r dragdropdo-openclaw-skill ~/.openclaw/skills/dragdropdo
chmod +x ~/.openclaw/skills/dragdropdo/scripts/d3.sh
```

### Option B — Symlink from this repo

```bash
ln -s "$(pwd)/dragdropdo-openclaw-skill" ~/.openclaw/skills/dragdropdo
chmod +x dragdropdo-openclaw-skill/scripts/d3.sh
```

### Option C — Workspace-level (per-agent)

```bash
cp -r dragdropdo-openclaw-skill /path/to/openclaw/workspace/skills/dragdropdo
chmod +x /path/to/openclaw/workspace/skills/dragdropdo/scripts/d3.sh
```

## Configure your API key

Add your DragDropDo API key to `~/.openclaw/openclaw.json`:

```json
{
  "skills": {
    "entries": {
      "dragdropdo": {
        "enabled": true,
        "apiKey": "d3_live_your_key_here",
        "env": {
          "D3_API_KEY": "d3_live_your_key_here"
        }
      }
    }
  }
}
```

Or if you already have `D3_API_KEY` in your shell environment, just enable the skill:

```json
{
  "skills": {
    "entries": {
      "dragdropdo": {
        "enabled": true
      }
    }
  }
}
```

## Reload & verify

```bash
# From chat
/new

# Or restart the gateway
openclaw gateway restart

# Check it loaded
openclaw skills list
```

You should see `dragdropdo` in the output.

## Usage

Just talk to your agent naturally:

| Prompt | What happens |
|--------|-------------|
| *"Convert resume.docx to PDF"* | Uploads → converts → returns download link |
| *"Compress all PDFs in ~/reports/"* | Uploads each → compresses → returns links |
| *"Merge invoice-1.pdf and invoice-2.pdf"* | Uploads both → merges → returns link |
| *"Lock report.pdf with password secret123"* | Uploads → locks → returns link |
| *"What formats can I convert a PNG to?"* | Checks supported operations |
| *"Zip these three files together"* | Uploads all → zips → returns link |

## How it works

```
User: "Convert my doc to PDF"
         │
         ▼
OpenClaw agent reads SKILL.md instructions
         │
         ▼
1. bash d3.sh upload /path/to/doc.docx   →  file_key
2. curl POST /api/v1/do { convert }       →  main_task_id
3. bash d3.sh poll <task_id>              →  download_link
         │
         ▼
Agent presents download link
```

The heavy lifting (presigned-URL multipart upload, status polling) is handled by `scripts/d3.sh`.

## Helper script reference

The `scripts/d3.sh` script can also be used standalone:

```bash
export D3_API_KEY="d3_live_your_key_here"

# Upload a file
FILE_KEY=$(bash scripts/d3.sh upload /path/to/file.pdf)

# Check supported operations
bash scripts/d3.sh supported pdf convert

# Poll a task
bash scripts/d3.sh poll <main_task_id>
```

### Commands

| Command | Arguments | Output |
|---------|-----------|--------|
| `upload` | `<file_path>` | Bare `file_key` UUID |
| `poll` | `<task_id> [timeout_s] [interval_s]` | Final status JSON |
| `supported` | `<ext> [action]` | Supported operations JSON |

### Environment variables

| Variable | Required | Default |
|----------|----------|---------|
| `D3_API_KEY` | Yes | — |
| `D3_BASE_URL` | No | `https://api.dragdropdo.com` |

## Project structure

```
dragdropdo-openclaw-skill/
├── SKILL.md                 # Skill definition (frontmatter + agent instructions)
├── scripts/
│   └── d3.sh                # Upload/poll/supported-operation helper
├── examples/
│   └── openclaw.json        # Example OpenClaw config snippet
├── LICENSE
└── README.md
```

## API reference

This skill wraps the DragDropDo Business API:

| Endpoint | Method | Purpose |
|----------|--------|---------|
| `/api/v1/initiate-upload` | POST | Start multipart upload |
| `/api/v1/complete-upload` | POST | Finalize upload |
| `/api/v1/do` | POST | Create an operation |
| `/api/v1/supported-operation` | POST | Query supported formats |
| `/api/v1/status/:taskId` | GET | Check operation status |

Full API docs: [dragdropdo.com/docs](https://dragdropdo.com/docs)

## License

MIT
