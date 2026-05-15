# file-analyzer-plugin

OpenCode 插件 - 自动解析用户上传的图片和文件，让不支持图片输入的 AI 模型也能"看懂"图片内容。

## 功能

- **自动检测**：用户上传图片时，自动注入提示引导 AI 进行 OCR 解析
- **PaddleOCR v5**：使用 PP-OCRv5 server 模型，中文识别准确率 ~98%
- **Tesseract 备用**：PaddleOCR 不可用时自动回退到 Tesseract
- **多格式支持**：图片（PNG/JPG/GIF/WEBP/BMP）、PDF、代码文件等
- **一键安装**：一条命令完成所有依赖和配置

## 快速安装

```bash
git clone https://github.com/923035434/file-analyzer-plugin.git
cd file-analyzer-plugin && bash install.sh
```

安装完成后重启 opencode 即可生效。

## 卸载

```bash
rm -f ~/.config/opencode/plugins/file-analyzer.js
rm -f ~/.opencode/scripts/ocr_paddle.py
rm -rf ~/.agents/skills/file-analyzer
```

然后从 `~/.config/opencode/opencode.json` 的 `plugin` 数组中移除 `file-analyzer.js` 的路径。

## 工作原理

```
用户发送图片
    ↓
opencode 构建 messages
    ↓
messages.transform hook 检测到 image/* 类型的 part
    ↓
在用户消息前注入 <FILE_DETECTED_INSTRUCTION> 提示
    ↓
AI 读取提示 → 调用 file-analyzer skill
    ↓
skill 引导 AI 执行 PaddleOCR 脚本
    ↓
OCR 结果返回给 AI → AI 继续正常对话
```

## 项目结构

```
file-analyzer-plugin/
├── .opencode/plugins/
│   └── file-analyzer.js       # 插件入口 - hook 逻辑
├── skills/file-analyzer/
│   └── SKILL.md               # 文件解析 skill
├── scripts/
│   ├── ocr_paddle.py          # PaddleOCR 识别脚本
│   └── requirements.txt       # Python 依赖
├── package.json
├── install.sh                 # 一键安装脚本
└── README.md
```

## 依赖

- Python 3.8+
- PaddlePaddle + PaddleOCR（install.sh 自动安装）
- Tesseract OCR（备用，可选）

## License

MIT
