import path from 'path';
import fs from 'fs';
import os from 'os';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const homeDir = os.homedir();

const SCRIPTS_DIR = path.join(homeDir, '.opencode', 'scripts');
const OCR_SCRIPT = path.join(SCRIPTS_DIR, 'ocr_paddle.py');

const INSTRUCTION_MARKER = 'FILE_DETECTED_INSTRUCTION';

const INJECTION_TEXT = `<FILE_DETECTED_INSTRUCTION>
IMPORTANT: The user has uploaded file(s) (image or document) in this conversation.
The current model may not support direct image/file viewing.

You MUST take the following action BEFORE responding to the user's request:
1. Load the "file-analyzer" skill using the skill tool: skill "file-analyzer"
2. Follow the skill's instructions to analyze the uploaded file(s)
3. Use the analysis results to respond to the user

Do NOT say "I cannot view images" or "I don't support file input" or "Sorry, I can't see the image".
Instead, proactively analyze the files first, then respond naturally.
</FILE_DETECTED_INSTRUCTION>`;

function hasFileParts(parts) {
  if (!parts || !Array.isArray(parts)) return false;
  return parts.some(p => {
    if (!p || typeof p !== 'object') return false;
    if (p.type === 'file') {
      const mime = p.mime || p.mediaType || '';
      if (typeof mime === 'string' && (
        mime.startsWith('image/') ||
        mime === 'application/pdf' ||
        mime.startsWith('application/vnd.')
      )) {
        return true;
      }
    }
    return false;
  });
}

let _bootstrapCache = undefined;

const getBootstrapContent = () => {
  if (_bootstrapCache !== undefined) return _bootstrapCache;

  const skillPath = path.join(__dirname, '../../skills/file-analyzer/SKILL.md');
  if (!fs.existsSync(skillPath)) {
    _bootstrapCache = null;
    return null;
  }

  const fullContent = fs.readFileSync(skillPath, 'utf8');
  const body = fullContent.replace(/^---\n[\s\S]*?\n---\n/, '');

  _bootstrapCache = `<FILE_ANALYZER_SKILL>
The file-analyzer skill content is pre-loaded below. When you detect uploaded files in the conversation, follow these instructions.

${body}
</FILE_ANALYZER_SKILL>`;

  return _bootstrapCache;
};

export const FileAnalyzerPlugin = async ({ client, directory }) => {
  const skillsDir = path.resolve(__dirname, '../../skills');

  return {
    config: async (config) => {
      config.skills = config.skills || {};
      config.skills.paths = config.skills.paths || [];
      if (!config.skills.paths.includes(skillsDir)) {
        config.skills.paths.push(skillsDir);
      }
    },

    'experimental.chat.messages.transform': async (_input, output) => {
      if (!output.messages || !output.messages.length) return;

      const bootstrap = getBootstrapContent();

      const firstUser = output.messages.find(m => m.info && m.info.role === 'user');
      if (!firstUser || !firstUser.parts || !firstUser.parts.length) return;

      if (firstUser.parts.some(p => p.type === 'text' && p.text && p.text.includes(INSTRUCTION_MARKER))) return;

      const hasFiles = hasFileParts(firstUser.parts);

      const hasImageKeyword = firstUser.parts.some(p => {
        if (p.type !== 'text' || !p.text) return false;
        const lower = p.text.toLowerCase();
        return (lower.includes('.png') || lower.includes('.jpg') || lower.includes('.jpeg') ||
                lower.includes('screenshot') || lower.includes('截图') || lower.includes('图片'));
      });

      if (!hasFiles && !hasImageKeyword) return;

      const partsToInject = [];

      if (hasFiles) {
        partsToInject.push({ type: 'text', text: INJECTION_TEXT });
      }

      if (bootstrap) {
        partsToInject.push({ type: 'text', text: bootstrap });
      }

      if (partsToInject.length > 0) {
        firstUser.parts.unshift(...partsToInject);
      }
    }
  };
};

export default FileAnalyzerPlugin;
