#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOME_DIR="$HOME"
OPENCODE_CONFIG_DIR="$HOME_DIR/.config/opencode"
OPENCODE_SCRIPTS_DIR="$HOME_DIR/.opencode/scripts"
AGENTS_SKILLS_DIR="$HOME_DIR/.agents/skills"
OPENCODE_PLUGINS_DIR="$OPENCODE_CONFIG_DIR/plugins"
OPENCODE_CONFIG="$OPENCODE_CONFIG_DIR/opencode.json"
OPENCODE_DB="$HOME_DIR/.local/share/opencode/opencode.db"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

info()  { echo -e "${BLUE}[INFO]${NC} $*"; }
ok()    { echo -e "${GREEN}[OK]${NC} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
err()   { echo -e "${RED}[ERROR]${NC} $*"; }

check_command() {
    if command -v "$1" &>/dev/null; then
        return 0
    fi
    return 1
}

find_python3() {
    for py in python3.12 python3.11 python3.10 python3.9 python3.8 python3; do
        if check_command "$py"; then
            echo "$py"
            return 0
        fi
    done
    return 1
}

install_paddleocr() {
    local py="$1"
    info "Installing PaddleOCR and PaddlePaddle..."
    
    $py -m pip install --upgrade pip --quiet 2>/dev/null || true
    $py -m pip install paddlepaddle paddleocr --quiet 2>/dev/null
    
    if $py -c "import paddleocr" 2>/dev/null; then
        ok "PaddleOCR installed successfully"
        return 0
    else
        warn "PaddleOCR installation failed, will fall back to Tesseract"
        return 1
    fi
}

install_tesseract() {
    if check_command tesseract; then
        ok "Tesseract already installed"
        return 0
    fi
    
    info "Installing Tesseract OCR..."
    if check_command apt-get; then
        sudo apt-get update -qq && sudo apt-get install -y -qq tesseract-ocr tesseract-ocr-chi-sim
    elif check_command yum; then
        sudo yum install -y tesseract tesseract-langpack-chi_sim 2>/dev/null || \
        sudo yum install -y tesseract
    elif check_command dnf; then
        sudo dnf install -y tesseract tesseract-langpack-chi_sim 2>/dev/null || \
        sudo dnf install -y tesseract
    elif check_command brew; then
        brew install tesseract tesseract-lang
    else
        warn "Cannot install Tesseract automatically. Please install it manually."
        return 1
    fi
    
    if check_command tesseract; then
        ok "Tesseract installed"
        return 0
    else
        warn "Tesseract installation failed"
        return 1
    fi
}

copy_plugin_files() {
    info "Copying plugin files..."
    
    mkdir -p "$OPENCODE_PLUGINS_DIR"
    mkdir -p "$OPENCODE_SCRIPTS_DIR"
    mkdir -p "$AGENTS_SKILLS_DIR/file-analyzer"
    
    cp "$SCRIPT_DIR/.opencode/plugins/file-analyzer.js" "$OPENCODE_PLUGINS_DIR/file-analyzer.js"
    ok "Plugin JS copied to $OPENCODE_PLUGINS_DIR/file-analyzer.js"
    
    cp "$SCRIPT_DIR/scripts/ocr_paddle.py" "$OPENCODE_SCRIPTS_DIR/ocr_paddle.py"
    chmod +x "$OPENCODE_SCRIPTS_DIR/ocr_paddle.py"
    ok "OCR script copied to $OPENCODE_SCRIPTS_DIR/ocr_paddle.py"
    
    if [ -f "$SCRIPT_DIR/skills/file-analyzer/SKILL.md" ]; then
        cp "$SCRIPT_DIR/skills/file-analyzer/SKILL.md" "$AGENTS_SKILLS_DIR/file-analyzer/SKILL.md"
        ok "Skill copied to $AGENTS_SKILLS_DIR/file-analyzer/SKILL.md"
    fi
    
    return 0
}

update_opencode_config() {
    if [ ! -f "$OPENCODE_CONFIG" ]; then
        warn "opencode.json not found at $OPENCODE_CONFIG"
        warn "Please configure opencode first, then re-run this script"
        return 1
    fi
    
    info "Checking opencode.json for plugin registration..."
    
    if grep -q "file-analyzer" "$OPENCODE_CONFIG" 2>/dev/null; then
        ok "Plugin already registered in opencode.json"
        return 0
    fi
    
    if ! check_command python3 && ! check_command python; then
        err "Python3 required to update config"
        return 1
    fi
    
    local py
    py=$(check_command python3 && echo "python3" || echo "python")
    
    $py << 'PYEOF'
import json, sys

config_path = sys.argv[1] if len(sys.argv) > 1 else ""
if not config_path:
    import os
    config_path = os.path.expanduser("~/.config/opencode/opencode.json")

with open(config_path, 'r') as f:
    config = json.load(f)

plugins = config.get("plugin", [])
plugin_path = os.path.expanduser("~/.config/opencode/plugins/file-analyzer.js")

if not isinstance(plugins, list):
    plugins = []

already = any(
    (isinstance(p, str) and "file-analyzer" in p) or
    (isinstance(p, list) and len(p) > 0 and "file-analyzer" in str(p[0]))
    for p in plugins
)

if not already:
    plugins.append(plugin_path)
    config["plugin"] = plugins
    with open(config_path, 'w') as f:
        json.dump(config, f, indent=2, ensure_ascii=False)
    print("ADDED")
else:
    print("EXISTS")
PYEOF
    
    ok "Plugin registered in opencode.json"
    return 0
}

verify_installation() {
    info "Verifying installation..."
    local all_ok=true
    
    if [ -f "$OPENCODE_PLUGINS_DIR/file-analyzer.js" ]; then
        ok "Plugin file exists"
    else
        err "Plugin file missing"
        all_ok=false
    fi
    
    if [ -f "$OPENCODE_SCRIPTS_DIR/ocr_paddle.py" ]; then
        ok "OCR script exists"
    else
        err "OCR script missing"
        all_ok=false
    fi
    
    if [ -f "$AGENTS_SKILLS_DIR/file-analyzer/SKILL.md" ]; then
        ok "Skill file exists"
    else
        err "Skill file missing"
        all_ok=false
    fi
    
    local py
    py=$(find_python3 2>/dev/null || echo "")
    if [ -n "$py" ]; then
        if $py -c "import paddleocr" 2>/dev/null; then
            ok "PaddleOCR available"
        elif check_command tesseract; then
            ok "Tesseract available (fallback)"
        else
            warn "No OCR engine available - OCR will not work"
            all_ok=false
        fi
    fi
    
    if [ "$all_ok" = true ]; then
        echo ""
        ok "========================================="
        ok "  file-analyzer-plugin installed!  "
        ok "========================================="
        echo ""
        info "Restart opencode to activate the plugin."
        info "When you upload an image, the AI will automatically analyze it."
        return 0
    else
        echo ""
        warn "Installation completed with warnings."
        warn "Some features may not work until issues are resolved."
        return 1
    fi
}

main() {
    echo ""
    echo "======================================"
    echo " file-analyzer-plugin installer"
    echo "======================================"
    echo ""
    
    local py
    py=$(find_python3 2>/dev/null || true)
    if [ -z "$py" ]; then
        err "Python 3.8+ is required but not found"
        err "Please install Python 3.8+ and re-run"
        exit 1
    fi
    info "Using Python: $py ($($py --version 2>&1))"
    
    install_tesseract || true
    
    install_paddleocr "$py" || true
    
    copy_plugin_files
    
    update_opencode_config || true
    
    verify_installation
}

main "$@"
