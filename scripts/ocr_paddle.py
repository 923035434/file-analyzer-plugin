#!/usr/bin/env python3
import sys
import os
import warnings
import json

warnings.filterwarnings('ignore')

def find_python():
    for candidate in ['python3.8', 'python3.9', 'python3.10', 'python3.11', 'python3.12', 'python3']:
        path = os.popen(f'which {candidate} 2>/dev/null').read().strip()
        if path:
            return path
    return sys.executable

def check_paddleocr():
    try:
        import paddleocr
        return True
    except ImportError:
        return False

def run_paddleocr(image_path):
    from paddleocr import PaddleOCR
    ocr = PaddleOCR(use_textline_orientation=True, lang='ch')
    result = ocr.predict(image_path)
    for item in result:
        if isinstance(item, dict) and 'rec_texts' in item:
            return list(zip(item['rec_texts'], item['rec_scores']))
        if hasattr(item, 'get') and 'rec_texts' in dict(item):
            d = dict(item)
            return list(zip(d['rec_texts'], d['rec_scores']))
        if hasattr(item, '__getitem__'):
            try:
                keys = item.keys() if hasattr(item, 'keys') else []
                if 'rec_texts' in list(keys):
                    texts = item['rec_texts']
                    scores = item['rec_scores']
                    return list(zip(texts, scores))
            except:
                pass
    return []

def run_tesseract(image_path):
    import subprocess
    result = subprocess.run(
        ['tesseract', image_path, 'stdout', '-l', 'chi_sim+eng', '--psm', '6'],
        capture_output=True, text=True, timeout=30
    )
    text = result.stdout.strip()
    if text:
        return [(line, 0.0) for line in text.split('\n') if line.strip()]
    return []

def extract_from_db():
    db_paths = [
        os.path.expanduser('~/.local/share/opencode/opencode.db'),
        os.path.expanduser('~/.opencode/opencode.db'),
    ]
    for db_path in db_paths:
        if os.path.exists(db_path):
            return db_path
    return None

def extract_image_from_db(db_path, output_path='/tmp/uploaded_file.png'):
    import sqlite3
    conn = sqlite3.connect(db_path)
    cursor = conn.cursor()
    cursor.execute("""
        SELECT data FROM part 
        WHERE json_extract(data, '$.type')='file' 
        ORDER BY time_created DESC LIMIT 1
    """)
    row = cursor.fetchone()
    conn.close()
    if not row:
        return None
    import json as _json
    data = _json.loads(row[0])
    url = data.get('url', '')
    if ',' not in url:
        return None
    b64 = url.split(',', 1)[1]
    import base64
    mime = 'image/png'
    if ':' in url:
        mime = url.split(':')[1].split(';')[0]
    ext = 'png'
    if 'jpeg' in mime or 'jpg' in mime: ext = 'jpg'
    elif 'gif' in mime: ext = 'gif'
    elif 'webp' in mime: ext = 'webp'
    out = output_path.rsplit('.', 1)[0] + '.' + ext
    with open(out, 'wb') as f:
        f.write(base64.b64decode(b64))
    return out

def main():
    if len(sys.argv) < 2:
        print("Usage: ocr_paddle.py <image_path> [--json]")
        print("       ocr_paddle.py --from-db [--json]")
        sys.exit(1)

    output_json = '--json' in sys.argv

    image_path = None
    if '--from-db' in sys.argv:
        db_path = extract_from_db()
        if not db_path:
            print("ERROR: opencode database not found", file=sys.stderr)
            sys.exit(1)
        image_path = extract_image_from_db(db_path)
        if not image_path:
            print("ERROR: no image found in database", file=sys.stderr)
            sys.exit(1)
        print(f"Extracted image to: {image_path}", file=sys.stderr)
    else:
        image_path = sys.argv[1]
        if image_path == '--json':
            print("ERROR: no image path specified", file=sys.stderr)
            sys.exit(1)

    if not os.path.exists(image_path):
        print(f"ERROR: file not found: {image_path}", file=sys.stderr)
        sys.exit(1)

    results = []

    if check_paddleocr():
        try:
            results = run_paddleocr(image_path)
        except Exception as e:
            print(f"PaddleOCR failed: {e}", file=sys.stderr)
            results = []

    if not results:
        try:
            results = run_tesseract(image_path)
        except Exception as e:
            print(f"Tesseract failed: {e}", file=sys.stderr)

    if not results:
        print("ERROR: OCR produced no results", file=sys.stderr)
        sys.exit(1)

    if output_json:
        output = []
        for text, score in results:
            output.append({"text": text, "confidence": round(score, 4)})
        print(json.dumps(output, ensure_ascii=False, indent=2))
    else:
        print("=" * 60)
        print("OCR Results")
        print("=" * 60)
        for text, score in results:
            if score > 0:
                print(f"[{score:.1%}] {text}")
            else:
                print(f"  {text}")
        print("=" * 60)
        print(f"\nTotal lines: {len(results)}")

if __name__ == '__main__':
    main()
