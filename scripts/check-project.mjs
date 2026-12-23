#!/usr/bin/env node
// Статическая проверка проекта MChat без Xcode: plist/json, баланс скобок Swift,
// дубликаты типов, наличие путей из project.yml. Запуск: node scripts/check-project.mjs
import fs from 'node:fs';
import path from 'node:path';

const root = path.resolve(process.argv[2] || path.join(import.meta.dirname, '..'));
const problems = [];
const warns = [];
const rel = p => path.relative(root, p).replace(/\\/g, '/');

function walk(dir, out = []) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    if (['.git', 'build', 'DerivedData', 'dist', 'Payload'].includes(e.name)) continue;
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p, out); else out.push(p);
  }
  return out;
}

const files = walk(root);
const swift = files.filter(f => f.endsWith('.swift'));

// 1. JSON/plist
const plist = path.join(root, 'Resources', 'Info.plist');
if (!fs.existsSync(plist)) problems.push('Resources/Info.plist отсутствует');
else {
  const txt = fs.readFileSync(plist, 'utf8');
  if (!txt.includes('<plist') || !txt.includes('</plist>')) problems.push('Info.plist: не XML plist');
  for (const key of ['CFBundleDisplayName', 'CFBundleIdentifier', 'UILaunchScreen', 'NSMicrophoneUsageDescription', 'NSCameraUsageDescription']) {
    if (!txt.includes(`<key>${key}</key>`)) problems.push(`Info.plist: нет ключа ${key}`);
  }
}
for (const f of files.filter(f => f.endsWith('.json'))) {
  try { JSON.parse(fs.readFileSync(f, 'utf8')); } catch (e) { problems.push(`${rel(f)}: невалидный JSON (${e.message})`); }
}

// 2. project.yml: существование исходных путей
const proj = path.join(root, 'project.yml');
if (!fs.existsSync(proj)) problems.push('project.yml отсутствует');
else {
  const yml = fs.readFileSync(proj, 'utf8');
  for (const m of yml.matchAll(/^\s*-\s*path:\s*(\S+)\s*$/gm)) {
    const p = path.join(root, m[1]);
    if (!fs.existsSync(p)) problems.push(`project.yml: путь не найден: ${m[1]}`);
  }
}
for (const p of ['.github/workflows/ios-build.yml', 'scripts/install-ios-usb.sh']) {
  if (!fs.existsSync(path.join(root, p))) warns.push(`нет ${p}`);
}

// 3. Swift: баланс скобок и дубликаты типов
const typeDecl = new Map();
function stripSwift(src) {
  // Возвращает код без комментариев и строковых литералов (включая многострочные и сырые).
  let out = '';
  let i = 0, line = 1;
  const n = src.length;
  const push = (s) => { out += s; line += (s.match(/\n/g) || []).length; };
  while (i < n) {
    const c = src[i], d = src[i + 1];
    if (c === '/' && d === '/') { while (i < n && src[i] !== '\n') i++; continue; }
    if (c === '/' && d === '*') {
      let depth = 1; i += 2; push(' ');
      while (i < n && depth > 0) {
        if (src[i] === '/' && src[i + 1] === '*') { depth++; i += 2; }
        else if (src[i] === '*' && src[i + 1] === '/') { depth--; i += 2; }
        else { if (src[i] === '\n') push('\n'); i++; }
      }
      continue;
    }
    if (c === '"') {
      const mult = src.startsWith('"""', i);
      i += mult ? 3 : 1; push('""'); let startLine = line;
      while (i < n) {
        if (src[i] === '\\' && !mult && i + 1 < n) { if (src[i + 1] === '\n') line++; i += 2; continue; }
        if (src[i] === '\\' && mult && src[i + 1] === '(') { // интерполяция: пропускаем до парной скобки
          let depth = 1; i += 2; while (i < n && depth > 0) { if (src[i] === '(') depth++; else if (src[i] === ')') depth--; if (src[i] === '\n') line++; i++; }
          continue;
        }
        if (mult && src.startsWith('"""', i)) { i += 3; break; }
        if (!mult && src[i] === '"') { i++; break; }
        if (src[i] === '\n') { if (!mult) { problems.push(`строка ${startLine}: незакрытая строка`); } line++; }
        i++;
      }
      continue;
    }
    if (c === '\n') line++;
    push(c); i++;
  }
  return out;
}
const pairs = { '}': '{', ')': '(', ']': '[' };
for (const f of swift) {
  const raw = fs.readFileSync(f, 'utf8');
  if (raw.charCodeAt(0) === 0xFEFF) problems.push(`${rel(f)}: BOM в начале файла`);
  const src = raw.replace(/^\uFEFF/, '');
  // грубая проверка: считаем скобки с учётом строк/комментариев построчно
  let i = 0, lineNo = 1; const stack = []; const n = src.length;
  let inBlock = 0;
  const skipString = (quoteLen) => { i += quoteLen; while (i < n) {
    if (inBlock > 1 && src[i] === '\\' && src[i + 1] === '(') { let d = 1; i += 2; while (i < n && d > 0) { if (src[i] === '(') d++; else if (src[i] === ')') d--; if (src[i] === '\n') lineNo++; i++; } continue; }
    if (src[i] === '\\') { i += 2; continue; }
    if (inBlock > 1 && src.startsWith('"""', i)) { i += 3; inBlock = 0; return; }
    if (inBlock === 1 && src[i] === '"') { i++; inBlock = 0; return; }
    if (src[i] === '\n') lineNo++;
    i++;
  } return; };
  while (i < n) {
    const c = src[i], d = src[i + 1];
    if (c === '\n') { lineNo++; i++; continue; }
    if (c === '/' && d === '/') { while (i < n && src[i] !== '\n') i++; continue; }
    if (c === '/' && d === '*') { let depth = 1; i += 2; while (i < n && depth > 0) { if (src[i] === '/' && src[i + 1] === '*') { depth++; i += 2; } else if (src[i] === '*' && src[i + 1] === '/') { depth--; i += 2; } else { if (src[i] === '\n') lineNo++; i++; } } continue; }
    if (c === '"') { if (src.startsWith('"""', i)) { inBlock = 3; skipString(3); } else { inBlock = 1; skipString(1); } continue; }
    if ('{(['.includes(c)) { stack.push({ c, lineNo }); i++; continue; }
    if ('})]'.includes(c)) {
      const top = stack.pop();
      if (!top || top.c !== pairs[c]) problems.push(`${rel(f)}:${lineNo}: несогласованная скобка '${c}'${top ? ` (открыта '${top.c}' на строке ${top.lineNo})` : ''}`);
      i++; continue;
    }
    i++;
  }
  for (const s of stack) problems.push(`${rel(f)}:${s.lineNo}: не закрыта скобка '${s.c}'`);

  const code = stripSwift(src);
  const re = /^\s*(?:(?:public|internal|private|fileprivate|final|open|indirect)\s+)*(struct|class|enum|protocol|actor|extension)\s+([A-Za-z_][A-Za-z0-9_]*)/gm;
  for (const m of code.matchAll(re)) {
    if (m[1] === 'extension') continue;
    const key = m[2];
    if (typeDecl.has(key)) problems.push(`дубликат типа ${key}: ${typeDecl.get(key)} и ${rel(f)}`);
    else typeDecl.set(key, rel(f));
  }
  // непарные `#if` / `#endif`
  const ifs = (code.match(/^\s*#if\b/gm) || []).length, ends = (code.match(/^\s*#endif\b/gm) || []).length;
  if (ifs !== ends) problems.push(`${rel(f)}: #if (${ifs}) != #endif (${ends})`);
}

// 4. Ссылки из Tests на глобальные функции из Core
const testCode = swift.filter(f => f.includes(`${path.sep}Tests${path.sep}`))
  .map(f => stripSwift(fs.readFileSync(f, 'utf8'))).join('\n');
const coreCode = swift.filter(f => !f.includes(`${path.sep}Tests${path.sep}`))
  .map(f => stripSwift(fs.readFileSync(f, 'utf8'))).join('\n');
const called = new Set();
for (const m of testCode.matchAll(/\b([a-z][A-Za-z0-9_]*)\s*\(/g)) called.add(m[1]);
const declared = new Set();
for (const m of coreCode.matchAll(/\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)/g)) declared.add(m[1]);
const builtins = new Set(['XCTAssertEqual','XCTAssertTrue','XCTAssertFalse','XCTAssertNil','XCTAssertNotNil','XCTAssertGreaterThan','XCTAssertLessThan','XCTAssertThrowsError','XCTAssertNoThrow','XCTFail','min','max','abs','String','Int','Double','Bool','print','test']);
const testDecls = new Set();
for (const m of testCode.matchAll(/\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)/g)) testDecls.add(m[1]);
for (const name of called) {
  if (testDecls.has(name)) continue;
  if (!declared.has(name) && !builtins.has(name) && !typeDecl.has(name[0].toUpperCase() + name.slice(1))) {
    // это может быть метод типа или переменная-функция — только предупреждение
    warns.push(`тест вызывает '${name}(' — не найти глобальную функцию/тип в Core/App`);
  }
}

console.log(`Swift: ${swift.length}, всего файлов: ${files.length}, типов: ${typeDecl.size}`);
for (const w of warns) console.log(`WARN  ${w}`);
for (const p of problems) console.log(`ERROR ${p}`);
console.log(problems.length ? `ПРОВАЛ: ${problems.length} ошибок` : 'OK: ошибок не найдено');
process.exit(problems.length ? 1 : 0);
