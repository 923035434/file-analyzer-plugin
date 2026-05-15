---
name: file-analyzer
description: Use when user uploads images, screenshots, PDFs, or other files that need content extraction. Triggers automatically when files are detected in conversation. Performs OCR on images, reads PDFs, and extracts text from documents.
---

# File Analyzer Skill

Analyze uploaded files when the current model cannot directly view them.

## When to Use

- User uploads an image or screenshot
- User sends a file that needs content extraction
- The FILE_DETECTED_INSTRUCTION marker is present in the conversation

## File Analysis Workflow

### Step 1: Extract the File

Uploaded files are stored in the opencode SQLite database. Extract them using this approach:

```bash
# Find the latest file parts in the database
sqlite3 ~/.local/share/opencode/opencode.db \
  "SELECT id, json_extract(data, '$.type'), json_extract(data, '$.mime') \
   FROM part WHERE json_extract(data, '$.type')='file' \
   ORDER BY time_created DESC LIMIT 5"
```

Then extract the base64 data and save to a temp file:

```bash
python3 << 'PYEOF'
import sqlite3, base64, json, sys

db_path = "/root/.local/share/opencode/opencode.db"
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute("""
    SELECT data FROM part 
    WHERE json_extract(data, '$.type')='file' 
    ORDER BY time_created DESC LIMIT 1
""")
row = cursor.fetchone()
if row:
    data = json.loads(row[0])
    url = data.get('url', '')
    if ',' in url:
        b64 = url.split(',', 1)[1]
        mime = url.split(':')[1].split(';')[0] if ':' in url else 'image/png'
        ext = 'png'
        if 'jpeg' in mime or 'jpg' in mime: ext = 'jpg'
        elif 'gif' in mime: ext = 'gif'
        elif 'webp' in mime: ext = 'webp'
        elif 'pdf' in mime: ext = 'pdf'
        out = f'/tmp/uploaded_file.{ext}'
        with open(out, 'wb') as f:
            f.write(base64.b64decode(b64))
        print(out)
    else:
        print("ERROR: no base64 data found")
else:
    print("ERROR: no file found")
conn.close()
PYEOF
```

### Step 2: Analyze Based on File Type

#### Images (PNG, JPG, GIF, WEBP, BMP, TIFF)

Run PaddleOCR to extract text:

```bash
python3 ~/.opencode/scripts/ocr_paddle.py <image_path>
```

The script outputs recognized text with confidence scores.

If PaddleOCR fails, try Tesseract as fallback:

```bash
tesseract <image_path> stdout -l chi_sim+eng --psm 6
```

#### PDF Files

Use the pdf skill if available:

```
skill "pdf"
```

Or extract text directly:

```bash
python3 -c "
import subprocess
result = subprocess.run(['pdftotext', '<pdf_path>', '-'], capture_output=True, text=True)
print(result.stdout)
"
```

#### Code/Text Files

Read directly using the Read tool - no special processing needed.

#### Other Binary Files

Attempt file identification and extraction:

```bash
file <file_path>
```

Then use appropriate tools based on the file type.

### Step 3: Present Results

After analysis, present the extracted content to the user and continue with their original request. Format the results clearly:

```
**File Analysis Results** (from <filename>):
<extracted content>

Now responding to your request...
```

## Error Handling

- If OCR produces no text, inform the user the image may not contain readable text
- If file extraction fails, suggest the user describe the content instead
- Always attempt all available methods before giving up

## OCR Script Location

The PaddleOCR script is at: `~/.opencode/scripts/ocr_paddle.py`

If the script is missing, the plugin was not fully installed. Run the install script:
```bash
bash <plugin-dir>/install.sh
```
