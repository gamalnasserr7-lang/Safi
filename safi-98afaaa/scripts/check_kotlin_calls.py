#!/usr/bin/env python3
"""فحص نداءات Kotlin قبل الزيب: كل وسيط بالاسم لازم يكون معرّف في الدالة.

الكوتلن مش بيتصرّف على الجهاز اللي بيبني الزيب، فكل خطأ زي ده بيتكشف بعد
دفع وانتظار CI. السكربت ده بيقرا الملفات ويقارن أسماء الوسائط المسمّاة
بتوقيع الدالة في نفس الملف (بما فيها الدوال المحلية جوّه دوال تانية، ودي
اللي ضربتنا مرتين).

الاستخدام:
    python3 scripts/check_kotlin_calls.py android/android/app/src/main/kotlin

بيخرج بكود 1 لو لقى نداء فيه اسم مش موجود، وبيطبع كل نداء بالشكل:
    path:line: error: done(...) passes 'mode' which is not declared
        declared at path:line: (ok, stage, detail, path)
"""
from __future__ import annotations

import re
import sys
from dataclasses import dataclass
from pathlib import Path

KEYWORDS = {
    'if', 'for', 'while', 'when', 'catch', 'return', 'function', 'class',
    'object', 'interface', 'val', 'var', 'try', 'do', 'else', 'is', 'in',
    'super', 'this', 'throw', 'constructor', 'init', 'fun', 'package',
    'import', 'typealias', 'suspend', 'inline', 'operator', 'get', 'set',
}


def strip_noise(src: str) -> str:
    """بيشيل التعليقات والسلاسل النصية ويسيب نفس الطول والأنهار."""
    out = list(src)
    i = 0
    n = len(src)
    while i < n:
        ch = src[i]
        if ch == '/' and i + 1 < n and src[i + 1] == '/':
            while i < n and src[i] != '\n':
                out[i] = ' '
                i += 1
            continue
        if ch == '/' and i + 1 < n and src[i + 1] == '*':
            depth = 1
            out[i] = out[i + 1] = ' '
            i += 2
            while i < n and depth:
                if src.startswith('/*', i):
                    depth += 1
                    out[i] = out[i + 1] = ' '
                    i += 2
                    continue
                if src.startswith('*/', i):
                    depth -= 1
                    out[i] = out[i + 1] = ' '
                    i += 2
                    continue
                if src[i] != '\n':
                    out[i] = ' '
                i += 1
            continue
        if src.startswith('"""', i):
            out[i] = out[i + 1] = out[i + 2] = ' '
            i += 3
            while i < n and not src.startswith('"""', i):
                if src[i] != '\n':
                    out[i] = ' '
                i += 1
            if i < n:
                out[i] = out[i + 1] = out[i + 2] = ' '
                i += 3
            continue
        if ch == '"':
            out[i] = ' '
            i += 1
            while i < n and src[i] != '"':
                if src[i] == '\\' and i + 1 < n:
                    out[i] = out[i + 1] = ' '
                    i += 2
                    continue
                if src[i] != '\n':
                    out[i] = ' '
                i += 1
            if i < n:
                out[i] = ' '
                i += 1
            continue
        if ch == "'":
            out[i] = ' '
            i += 1
            while i < n and src[i] != "'":
                if src[i] == '\\' and i + 1 < n:
                    out[i] = out[i + 1] = ' '
                    i += 2
                    continue
                out[i] = ' '
                i += 1
            if i < n:
                out[i] = ' '
                i += 1
            continue
        i += 1
    return ''.join(out)


def match_paren(text: str, open_index: int) -> int:
    """بيرجّع فهرس القوس المقفول اللي بيقفل اللي عند open_index."""
    depth = 0
    for i in range(open_index, len(text)):
        if text[i] == '(':
            depth += 1
        elif text[i] == ')':
            depth -= 1
            if depth == 0:
                return i
    return -1


def match_brace(text: str, open_index: int) -> int:
    depth = 0
    for i in range(open_index, len(text)):
        if text[i] == '{':
            depth += 1
        elif text[i] == '}':
            depth -= 1
            if depth == 0:
                return i
    return -1


def split_top_level(text: str, sep: str = ',') -> list[str]:
    # السهم (->) فيه > وده كان بيخلي عدّ الأقواس بالسالب، فالفواصل اللي بعده
    # ماكانتش بتتقسم. بنشيله قبل العدّ.
    text = text.replace('->', '  ')
    parts: list[str] = []
    depth = 0
    current = []
    for ch in text:
        if ch in '([{<':
            depth += 1
        elif ch in ')]}>':
            depth -= 1
        if ch == sep and depth == 0:
            parts.append(''.join(current))
            current = []
            continue
        current.append(ch)
    parts.append(''.join(current))
    return parts


@dataclass
class Decl:
    name: str
    params: list[str]
    line: int
    owner: str | None = None
    path: str = ''
    scope: tuple[int, int] = (0, 0)


@dataclass
class Owner:
    name: str
    depth: int


@dataclass
class Call:
    name: str
    named: list[str]
    line: int
    text: str
    qualifier: str | None = None
    offset: int = 0


def line_of(text: str, offset: int) -> int:
    return text.count('\n', 0, offset) + 1


def param_names(param_text: str) -> list[str]:
    names: list[str] = []
    for raw in split_top_level(param_text):
        part = raw.strip()
        if not part:
            continue
        part = re.sub(r'@\w+(\([^)]*\))?', ' ', part).strip()
        for prefix in ('vararg ', 'crossinline ', 'noinline '):
            if part.startswith(prefix):
                part = part[len(prefix):].strip()
        head = part.split(':', 1)[0]
        head = head.split('=', 1)[0].strip()
        if re.fullmatch(r'[A-Za-z_]\w*', head):
            names.append(head)
    return names


def parse(text: str, path: str = '') -> tuple[list[Decl], list[Call]]:
    """بيطلع تعريفات الدوال (ومين صاحبها) وكل نداء فيه وسيط بالاسم."""
    decls: list[Decl] = []
    decl_spans: set[int] = set()
    owners: list[Owner] = []
    depth = 0
    fun_positions: list[tuple[int, int, str, int]] = []
    type_positions: list[tuple[int, str]] = []

    for i, ch in enumerate(text):
        if ch == '{':
            depth += 1
        elif ch == '}':
            depth -= 1
            while owners and owners[-1].depth >= depth:
                owners.pop()

    # مين صاحب كل دالة: آخر نوع (object/class) مفتوح قبلها.
    for m in re.finditer(r'\b(?:object|class|interface)\s+([A-Za-z_]\w*)', text):
        type_positions.append((m.start(), m.group(1)))

    def owner_at(offset: int) -> str | None:
        best: str | None = None
        for start, name in type_positions:
            if start > offset:
                break
            # النوع لسه مفتوح؟ بنشوف أقرب قوس فتح بعد اسمه.
            brace = text.find('{', start)
            if brace < 0 or brace > offset:
                continue
            closes = match_paren(text, brace) if False else None
            depth_here = text.count('{', brace, offset) - text.count('}', brace, offset)
            if depth_here > 0:
                best = name
        return best

    fun_ranges: list[tuple[int, int, int]] = []  # sig_start, body_start, body_end
    for m in re.finditer(r'\bfun\s+(?:<[^>]{0,200}>\s*)?(?:[\w.]+\.)?([A-Za-z_]\w*)\s*\(', text):
        name = m.group(1)
        open_index = text.index('(', m.start())
        close = match_paren(text, open_index)
        if close < 0:
            continue
        body_start = text.find('{', close)
        body_end = match_brace(text, body_start) if body_start >= 0 else -1
        if body_start < 0 or body_end < 0:
            body_start, body_end = close, close
        decls.append(
            Decl(
                name,
                param_names(text[open_index + 1:close]),
                line_of(text, m.start()),
                owner_at(m.start()),
                path,
            )
        )
        fun_ranges.append((m.start(), body_start, body_end))
        decl_spans.add(open_index)

    # نطاق كل دالة: جسم أقرب دالة شايلاها (دالة محلية)، وإلا جسم الكلاس.
    for decl, (sig, body_start, body_end) in zip(decls, fun_ranges):
        enclosing = None
        for other_sig, other_start, other_end in fun_ranges:
            if other_start < sig < other_end:
                if enclosing is None or other_start > enclosing[0]:
                    enclosing = (other_start, other_start, other_end)
        if enclosing is not None:
            decl.scope = (enclosing[1], enclosing[2])
        else:
            class_scope = None
            for start, _name in type_positions:
                brace = text.find('{', start)
                if brace < 0 or brace > sig:
                    continue
                end = match_brace(text, brace)
                if end > sig:
                    class_scope = (brace, end)
            decl.scope = class_scope if class_scope else (0, len(text))

    calls: list[Call] = []
    for m in re.finditer(r'([\w.]+)?\b([A-Za-z_]\w*)\s*\(', text):
        name = m.group(2)
        if name in KEYWORDS:
            continue
        open_index = text.index('(', m.end() - 1)
        if open_index in decl_spans:
            continue
        close = match_paren(text, open_index)
        if close < 0:
            continue
        args = text[open_index + 1:close]
        named: list[str] = []
        for arg in split_top_level(args):
            hit = re.match(r'\s*([A-Za-z_]\w*)\s*=(?!=)', arg)
            if hit:
                named.append(hit.group(1))
        if not named:
            continue
        prefix = (m.group(1) or '').rstrip('.')
        qualifier = None
        if prefix:
            parts = [p for p in prefix.split('.') if p]
            qualifier = parts[-1] if parts else None
        calls.append(Call(name, named, line_of(text, m.start()), args.strip()[:80], qualifier, m.start()))
    return decls, calls


def collect(roots: list[Path]) -> tuple[list[Path], list[Decl], list[Call]]:
    files: list[Path] = []
    for root in roots:
        if root.is_file():
            files.append(root)
        else:
            files.extend(sorted(root.rglob('*.kt')))
    decls: list[Decl] = []
    calls: list[Call] = []
    for path in files:
        raw = path.read_text(encoding='utf-8', errors='replace')
        text = strip_noise(raw)
        file_decls, file_calls = parse(text, str(path))
        decls.extend(file_decls)
        for call in file_calls:
            call.path = str(path)  # type: ignore[attr-defined]
            calls.append(call)
    return files, decls, calls


def check(roots: list[Path]) -> list[str]:
    files, decls, calls = collect(roots)
    index: dict[tuple[str | None, str], list[Decl]] = {}
    by_name: dict[str, list[Decl]] = {}
    for decl in decls:
        index.setdefault((decl.owner, decl.name), []).append(decl)
        by_name.setdefault(decl.name, []).append(decl)

    errors: list[str] = []
    for call in calls:
        path = getattr(call, 'path', '')
        if call.qualifier:
            options = index.get((call.qualifier, call.name), [])
            if not options:
                # نداء على نوع مش عندنا في الشجرة: توقيعه مش مسؤوليتنا.
                continue
        else:
            # نداء غير مؤهّل: أي تعريف بالاسم ده ممكن يكون المقصود (دوال
            # محلية جوّه دوال، أو أعضاء في الكلاس). لو أي واحد منهم بيقبل
            # الوسائط المسمّاة، النداء سليم.
            all_options = by_name.get(call.name, [])
            if not all_options:
                continue
            visible = [
                option for option in all_options
                if option.scope[0] <= call.offset <= option.scope[1]
                and option.path == path
            ]
            options = visible or all_options
        if any(set(call.named) <= set(option.params) for option in options):
            continue
        declared = '; '.join(
            f'{option.name}({", ".join(option.params)}) at {option.path}:{option.line}'
            for option in options
        )
        for name in call.named:
            if not any(name in option.params for option in options):
                errors.append(
                    f'{path}:{call.line}: error: {call.name}(...) passes '
                    f"'{name}' which is not declared\n"
                    f'    declared: {declared}'
                )
    return errors, len(files)


def main(argv: list[str]) -> int:
    roots = [Path(arg) for arg in argv[1:]] or [Path('.')]
    errors, count = check(roots)
    for error in errors:
        print(error)
    print(f'check_kotlin_calls: {count} files, {len(errors)} problems')
    return 1 if errors else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
