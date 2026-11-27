// Rebuild the Noto Sans KR link in index.html so Google Fonts serves only the Hangul and symbols the page
// uses (one small file per weight instead of about 20 slices). Run after changing the page's Korean text:
//   node tools/subset-font.mjs
import fs from 'node:fs';
const file = new URL('../index.html', import.meta.url);
let html = fs.readFileSync(file, 'utf8');
const body = html.replace(/<!--[\s\S]*?-->/g, '').replace(/<(script|style)[\s\S]*?<\/\1>/g, '');
const chars = [...new Set([...body].filter(c => c.codePointAt(0) > 0x7f))].sort().join('');
const url = 'https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;500&display=swap&text=' + encodeURIComponent(chars);
const re = /<link href="https:\/\/fonts\.googleapis\.com\/css2\?family=Noto\+Sans\+KR[^"]*" rel="stylesheet">/;
if (!re.test(html)) { console.error('Noto Sans KR link not found'); process.exit(1); }
html = html.replace(re, `<link href="${url.replace(/&/g, '&amp;')}" rel="stylesheet">`);
fs.writeFileSync(file, html);
console.log(`${chars.length} characters, URL ${url.length} bytes`);
