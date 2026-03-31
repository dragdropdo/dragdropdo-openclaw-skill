---
name: dragdropdo
description: Convert, compress, merge, zip, lock/unlock PDFs and other file operations via dragdropdo.com .
metadata:
  {
    "openclaw":
      {
        "emoji": "📄",
        "homepage": "https://dragdropdo.com",
        "requires": { "env": ["D3_API_KEY"], "bins": ["curl", "jq"] },
        "primaryEnv": "D3_API_KEY",
      },
  }
---

# DragDropDo — File Operations

You can convert, compress, merge, zip, lock, and unlock files using the DragDropDo Business API.

**API base:** `https://api.dragdropdo.com`
**Auth:** every request needs `Authorization: Bearer $D3_API_KEY`.

## Operations

| Action           | What it does                              | Parameters                                         |
| ---------------- | ----------------------------------------- | -------------------------------------------------- |
| `convert`        | Convert formats (pdf→png, docx→pdf, etc.) | `"convert_to": "<ext>"`                            |
| `compress`       | Reduce file size                          | `"compression_value": "recommended\|high\|low"`    |
| `merge`          | Combine files into one (e.g. PDFs)        | _(none — order follows file_keys array)_           |
| `zip`            | Create a ZIP archive                      | _(none)_                                           |
| `lock`           | Password-protect a PDF                    | `"password": "<pw>"`                               |
| `unlock`         | Remove PDF password                       | `"password": "<current_pw>"`                       |
| `reset_password` | Change PDF password                       | `"old_password": "<old>", "new_password": "<new>"` |

## Workflow

Every file operation is three steps: **upload → operate → poll**.

### Step 1 — Upload

Use the helper script. It handles the presigned-URL multipart flow.

```bash
FILE_KEY=$(bash "{baseDir}/scripts/d3.sh" upload "/absolute/path/to/file.pdf")
```

This returns a bare `file_key` UUID. For multiple files, run once per file.

### Step 2 — Create the operation

```bash
TASK_ID=$(curl -s -X POST "https://api.dragdropdo.com/api/v1/do" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $D3_API_KEY" \
  -d '{
    "action": "<action>",
    "file_keys": ["<file_key>"],
    "parameters": { ... }
  }' | jq -r '.data.main_task_id')
```

### Step 3 — Poll for result

```bash
bash "{baseDir}/scripts/d3.sh" poll "$TASK_ID"
```

Polls every 3 seconds. When done, prints JSON with `operation_status` and `files_data` containing `download_link` URLs. Present those links to the user.

## Check Supported Formats

Before converting, verify the target format is supported:

```bash
curl -s -X POST "https://api.dragdropdo.com/api/v1/supported-operation" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $D3_API_KEY" \
  -d '{"ext": "pdf", "action": "convert"}' | jq '.'
```

## Examples

**Convert DOCX → PDF:**

```bash
FK=$(bash "{baseDir}/scripts/d3.sh" upload "/path/to/doc.docx")
TID=$(curl -s -X POST "https://api.dragdropdo.com/api/v1/do" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $D3_API_KEY" \
  -d "{\"action\":\"convert\",\"file_keys\":[\"$FK\"],\"parameters\":{\"convert_to\":\"pdf\"}}" \
  | jq -r '.data.main_task_id')
bash "{baseDir}/scripts/d3.sh" poll "$TID"
```

**Compress a PDF:**

```bash
FK=$(bash "{baseDir}/scripts/d3.sh" upload "/path/to/large.pdf")
TID=$(curl -s -X POST "https://api.dragdropdo.com/api/v1/do" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $D3_API_KEY" \
  -d "{\"action\":\"compress\",\"file_keys\":[\"$FK\"],\"parameters\":{\"compression_value\":\"recommended\"}}" \
  | jq -r '.data.main_task_id')
bash "{baseDir}/scripts/d3.sh" poll "$TID"
```

**Merge two PDFs:**

```bash
FK1=$(bash "{baseDir}/scripts/d3.sh" upload "/path/to/first.pdf")
FK2=$(bash "{baseDir}/scripts/d3.sh" upload "/path/to/second.pdf")
TID=$(curl -s -X POST "https://api.dragdropdo.com/api/v1/do" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $D3_API_KEY" \
  -d "{\"action\":\"merge\",\"file_keys\":[\"$FK1\",\"$FK2\"]}" \
  | jq -r '.data.main_task_id')
bash "{baseDir}/scripts/d3.sh" poll "$TID"
```

**Lock a PDF with a password:**

```bash
FK=$(bash "{baseDir}/scripts/d3.sh" upload "/path/to/report.pdf")
TID=$(curl -s -X POST "https://api.dragdropdo.com/api/v1/do" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $D3_API_KEY" \
  -d "{\"action\":\"lock\",\"file_keys\":[\"$FK\"],\"parameters\":{\"password\":\"s3cret\"}}" \
  | jq -r '.data.main_task_id')
bash "{baseDir}/scripts/d3.sh" poll "$TID"
```

**Zip multiple files:**

```bash
FK1=$(bash "{baseDir}/scripts/d3.sh" upload "/path/to/a.pdf")
FK2=$(bash "{baseDir}/scripts/d3.sh" upload "/path/to/b.png")
TID=$(curl -s -X POST "https://api.dragdropdo.com/api/v1/do" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $D3_API_KEY" \
  -d "{\"action\":\"zip\",\"file_keys\":[\"$FK1\",\"$FK2\"]}" \
  | jq -r '.data.main_task_id')
bash "{baseDir}/scripts/d3.sh" poll "$TID"
```

## Important

- Always use **absolute** file paths.
- Upload returns a `file_key` UUID — you need it for every operation.
- Operations are **async** — always poll until `completed` or `failed`.
- Download links are **temporary** presigned URLs.
- If the user asks "what can I convert X to?", check supported formats first.
- For merge, the order of `file_keys` determines page order in the output.
