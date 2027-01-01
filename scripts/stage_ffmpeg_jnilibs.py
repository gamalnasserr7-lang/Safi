#!/usr/bin/env python3
"""بيحط مكتبات ffmpeg المشتركة جنب الملف التنفيذي في nativeLibraryDir.

المشكلة: `libffmpeg.so` في `nativeLibraryDir` ملف تنفيذي، وأندرويد ١٠+ بيمنع
`execve` على حاجة بره `nativeLibraryDir`، واللينكر بيقبل بس المسارات المسموح
بها في namespace التطبيق — يعني `LD_LIBRARY_PATH` على `packages/ffmpeg/usr/lib`
مش بيحل حاجة، والنتيجة `CANNOT LINK EXECUTABLE`.

الحل: ناخد قافلة `DT_NEEDED` الكاملة (الترانزيتيف) من `libffmpeg.so` ونحطها في
`jniLibs` عشان تتحزم في `lib/arm64-v8a/` وتتفك جنب `libffmpeg.so` بالظبط،
فاللينكر يلاقيها في نفس الـnamespace.

المكتبات بتيجي من حزمتين على Maven Central:
  ffmpeg-0.18.1.aar   -> jni/arm64-v8a/libffmpeg.so و libffmpeg.zip.so (usr/lib)
  library-0.18.1.aar  -> jni/arm64-v8a/libpython.zip.so (usr/lib)

السكربت بيتنزّلهم (أو بياخدهم من الكاش)، بيقرا الـELF، وبيكتب كل مكتبة باسم
الـSONAME بتاعها بالظبط (مثال: `libavcodec.so.61`) — لأن ده اللي اللينكر بيدوّر
عليه، مش `libavcodec.so`.

الاستخدام:
  python3 scripts/stage_ffmpeg_jnilibs.py            # تنفيذ عادي
  python3 scripts/stage_ffmpeg_jnilibs.py --check     # يتأكد من المخرَج الموجود
"""

from __future__ import annotations

import argparse
import os
import shutil
import struct
import sys
import urllib.request
import zipfile
from pathlib import Path

VERSION = "0.18.1"
GROUP = "io/github/junkfood02/youtubedl-android"
MAVEN = "https://repo1.maven.org/maven2"
ABI = "arm64-v8a"

# مكتبات النظام اللي مش بنشحنها: موجودة في /system/lib64 وبيحلها اللينكر بنفسه.
SYSTEM_LIBS = {
    "libc.so",
    "libm.so",
    "libdl.so",
    "liblog.so",
    "libstdc++.so",
    "libandroid.so",
    "libGLESv2.so",
    "libEGL.so",
    "libmediandk.so",
    "libc++_shared.so",
}

REPO_ROOT = Path(__file__).resolve().parent.parent
APP_DIR = REPO_ROOT / "android" / "android" / "app"
# بره app/build: `flutter clean` و`gradle clean` بيمسحوا app/build كله،
# والمكتبات دي بتتحضّر قبل البناء — فكان ترتيب الخطوات هو اللي بيحميها.
# الاسم من غير نقطة في الأول عن قصد: المجلدات اللي بتبدأ بنقطة بتتخطاها
# بعض أدوات الـglob والنسخ، وده كان ممكن يخلي AGP مايشوفش المكتبات.
# والمكتبات جوّه مجلد الـABI بالظبط، لأن mergeNativeLibs بيقرا
# <srcDir>/<abi>/<name>.so.
OUT_DIR = APP_DIR.parent / "staged-ffmpeg-jnilibs" / ABI
CACHE_DIR = APP_DIR / "build" / "ffmpeg-aar"

# نسخ WebP المبنية بـ16 ك.ب (CI بيبنيها، والمجلد بييجي من SAFI_WEBP_LIBS).
# الـAAR بيشحن libwebp/libwebpmux/libsharpyuv بـp_align=0x1000، وأندرويد 15
# على أجهزة بصفحات 16 ك.ب بيرفض تحميلها، وlibavcodec كله بيقف معاها.
# ملاحظة: المجلد ده بره app/build عشان `flutter clean` و`gradle clean`
# مايمسحوهوش في نص الـrun ويرجع التحضير بصمت لنسخ الـAAR (4 ك.ب).
WEBP_OVERRIDE_DIR = Path(
    os.environ.get("SAFI_WEBP_LIBS", str(APP_DIR.parent / ".webp-16k"))
)
WEBP_LIBS = ("libwebp.so", "libwebpmux.so", "libsharpyuv.so")

# ملاحظة مهمة: أي ترقية للـAAR (youtubedl-android ffmpeg) معناها إن الملفات
# التلاتة دي لازم تتراجع من جديد: إصدار الـWebP اللي جوه الـAAR ممكن يتغيّر،
# والنسخ المبنية عندنا لازم تفضل متوافقة معاه رمزًا ورمزًا (الفحص في
# symbol_gaps بيمسك ده).


# ---------------------------------------------------------------- ELF reading


def elf_needed(blob: bytes) -> list[str]:
    """بيرجّع DT_NEEDED من ملف ELF64 little-endian، أو ليستة فاضية."""
    if len(blob) < 64 or blob[:4] != b"\x7fELF" or blob[4] != 2:
        return []
    e_phoff = struct.unpack("<Q", blob[32:40])[0]
    e_phentsize = struct.unpack("<H", blob[54:56])[0]
    e_phnum = struct.unpack("<H", blob[56:58])[0]
    segments = []
    dynamic = None
    for i in range(e_phnum):
        off = e_phoff + i * e_phentsize
        if off + 56 > len(blob):
            break
        p_type = struct.unpack("<I", blob[off : off + 4])[0]
        p_offset, p_vaddr, _paddr, p_filesz = struct.unpack(
            "<QQQQ", blob[off + 8 : off + 40]
        )
        segments.append((p_type, p_offset, p_vaddr, p_filesz))
        if p_type == 2:  # PT_DYNAMIC
            dynamic = (p_offset, p_filesz)
    if dynamic is None:
        return []
    entries = []
    off = dynamic[0]
    while off + 16 <= dynamic[0] + dynamic[1]:
        tag, val = struct.unpack("<QQ", blob[off : off + 16])
        if tag == 0:
            break
        entries.append((tag, val))
        off += 16
    strtab_vaddr = next((val for tag, val in entries if tag == 5), None)
    if strtab_vaddr is None:
        return []
    strtab_off = None
    for p_type, p_offset, p_vaddr, p_filesz in segments:
        if p_type == 1 and p_vaddr <= strtab_vaddr < p_vaddr + p_filesz:
            strtab_off = p_offset + (strtab_vaddr - p_vaddr)
            break
    if strtab_off is None:
        return []

    def read_str(index: int) -> str:
        end = blob.index(b"\0", strtab_off + index)
        return blob[strtab_off + index : end].decode("utf-8", "replace")

    return [read_str(val) for tag, val in entries if tag == 1]


def elf_soname(blob: bytes) -> str | None:
    """DT_SONAME من ملف ELF64، أو None."""
    table = _strtab(blob)
    if table is None:
        return None
    strtab_off, _size, entries = table
    for tag, val, _entry_off in entries:
        if tag != 14:  # DT_SONAME
            continue
        start = strtab_off + val
        end = blob.index(b"\0", start)
        return blob[start:end].decode("utf-8", "replace")
    return None


def elf_verneed(blob: bytes) -> list[str]:
    """أسماء المكتبات اللي الملف بيطلب منها رموز مرقّمة (.gnu.version_r).

    لو libavcodec بيطلب إصدارًا معيّنًا من رمز في مكتبة WebP، والمكتبة
    المبنية عندنا مابتعرّفش إصدارات خالص، الطلب ده بيفشل وقت التحميل. عشان
    كده بنقرا القسم ده وبنرفض أي اعتماد على إصدارات في مكتبات WebP.
    """
    sections = _elf_sections(blob)
    if not sections:
        return []
    verneed = next((sec for sec in sections if sec[1] == 0x6FFFFFFE), None)
    if verneed is None:
        return []
    _name, _kind, offset, size, link = verneed
    if link <= 0 or link >= len(sections):
        return []
    str_off, str_size = sections[link][2], sections[link][3]
    strings = blob[str_off:str_off + str_size]
    names: list[str] = []
    cursor = offset
    end = offset + size
    while cursor + 16 <= end and cursor + 16 <= len(blob):
        vn_next = int.from_bytes(blob[cursor + 12:cursor + 16], "little")
        vn_file = int.from_bytes(blob[cursor + 4:cursor + 8], "little")
        if 0 < vn_file < len(strings):
            stop = strings.find(b"\0", vn_file)
            names.append(
                strings[vn_file:stop if stop != -1 else len(strings)].decode(
                    "utf-8", "replace"
                )
            )
        if vn_next == 0:
            break
        cursor += vn_next
    return names


def agp_name(soname: str) -> str:
    """اسم يعدّي فلتر AGP (لازم يخلص بـ`.so`) ويفضل فريد.

    AGP بيحزم من jniLibs الملفات اللي بتطابق `**/*.so` بس (ده في
    MergeNativeLibsTask نفسه، مش فلتر بنقدر نلغيه من الـDSL). واللينكر بيدوّر
    على الاسم بالظبط زي ما هو مكتوب في DT_NEEDED. فبنغيّر الاسم للشكل
    `libavcodec61.so` — أقصر من `libavcodec.so.61` فبنقدر نكتبه فوق القديم في
    نفس المكان في جدول النصوص، وبنغيّر DT_NEEDED وDT_SONAME معاه.
    """
    head, sep, tail = soname.partition(".so")
    if not sep:
        return soname
    return head + tail.replace(".", "") + ".so"


def _strtab(blob: bytes):
    """(offset, size, [(tag, val, entry_offset)]) لجدول نصوص ELF64."""
    # الحاجز ده مش شكلي: حمولات الـAAR بتوصل بامتداد .so ومش ELF، ومن غير
    # الحاجز هنا القراءة بتقع بـstruct.error والنص كله بيضيع بدل ما يترجع
    # «مفيش» والفحص يكمّل ويجمع باقي الأخطاء.
    if len(blob) < 64 or blob[:4] != b"\x7fELF" or blob[4] != 2:
        return None
    e_phoff = struct.unpack("<Q", blob[32:40])[0]
    e_phentsize = struct.unpack("<H", blob[54:56])[0]
    e_phnum = struct.unpack("<H", blob[56:58])[0]
    segments = []
    dynamic = None
    for i in range(e_phnum):
        off = e_phoff + i * e_phentsize
        p_type = struct.unpack("<I", blob[off : off + 4])[0]
        p_offset, p_vaddr, _paddr, p_filesz = struct.unpack(
            "<QQQQ", blob[off + 8 : off + 40]
        )
        segments.append((p_type, p_offset, p_vaddr, p_filesz))
        if p_type == 2:
            dynamic = (p_offset, p_filesz)
    if dynamic is None:
        return None
    entries = []
    off = dynamic[0]
    while off + 16 <= dynamic[0] + dynamic[1]:
        tag, val = struct.unpack("<QQ", blob[off : off + 16])
        if tag == 0:
            break
        entries.append((tag, val, off))
        off += 16
    strtab_vaddr = next((val for tag, val, _ in entries if tag == 5), None)
    if strtab_vaddr is None:
        return None
    for p_type, p_offset, p_vaddr, p_filesz in segments:
        if p_type == 1 and p_vaddr <= strtab_vaddr < p_vaddr + p_filesz:
            return p_offset + (strtab_vaddr - p_vaddr), p_filesz, entries
    return None


PT_LOAD = 1
PT_GNU_RELRO = 0x6474E552
PAGE_16K = 0x4000


def elf_layout_problems(blob: bytes) -> list[str]:
    """مشاكل التوافق مع صفحات 16 ك.ب في مقاطع ELF.

    أندرويد 15 (وبوابة Play) بيرفضوا مكتبة لو:
    * أي PT_LOAD ليه p_align أصغر من 0x4000، أو
    * p_offset وp_vaddr مش متوافقين مودولو 0x4000 (اللينكر بيفشل التحميل)، أو
    * نهاية PT_GNU_RELRO مش على حد 0x4000 ومش بالظبط على نهاية مقطع
      PT_LOAD قابل للكتابة.
    """
    if len(blob) < 0x40 or blob[:4] != b"\x7fELF" or blob[4] != 2:
        return ["مش ELF64"]
    phoff = int.from_bytes(blob[0x20:0x28], "little")
    phentsize = int.from_bytes(blob[0x36:0x38], "little")
    phnum = int.from_bytes(blob[0x38:0x3A], "little")
    if phentsize < 56 or phnum == 0 or phoff + phentsize * phnum > len(blob):
        return ["program headers مش مفهومة"]
    problems: list[str] = []
    # (بداية، نهاية، قابل للكتابة) لكل LOAD
    loads: list[tuple[int, int, bool]] = []
    relros: list[tuple[int, int]] = []
    for index in range(phnum):
        base = phoff + index * phentsize
        kind = int.from_bytes(blob[base:base + 4], "little")
        flags = int.from_bytes(blob[base + 0x04:base + 0x08], "little")
        if kind == PT_LOAD:
            offset = int.from_bytes(blob[base + 0x08:base + 0x10], "little")
            vaddr = int.from_bytes(blob[base + 0x10:base + 0x18], "little")
            memsz = int.from_bytes(blob[base + 0x28:base + 0x30], "little")
            align = int.from_bytes(blob[base + 0x30:base + 0x38], "little")
            if align < PAGE_16K:
                problems.append(f"PT_LOAD align=0x{align:x}")
            if offset % PAGE_16K != vaddr % PAGE_16K:
                problems.append(
                    f"PT_LOAD off/vaddr مش متوافقين (0x{offset % PAGE_16K:x}"
                    f"/0x{vaddr % PAGE_16K:x})"
                )
            loads.append((vaddr, vaddr + memsz, bool(flags & 0x2)))  # PF_W
        elif kind == PT_GNU_RELRO:
            vaddr = int.from_bytes(blob[base + 0x10:base + 0x18], "little")
            memsz = int.from_bytes(blob[base + 0x28:base + 0x30], "little")
            relros.append((vaddr, vaddr + memsz))
    # RELRO: نهايته إما على حد 0x4000، أو بالظبط على نهاية مقطع قابل للكتابة.
    # الشرط التاني هو اللي بيسمح بحالة شائعة: اللينكر بيحاذي نهاية RELRO على
    # نهاية آخر LOAD قابل للكتابة حتى لو مش متحاذية، وده مقبول عند التحميل.
    # المهم إن المقطع اللي جواه فعلًا W (وإلا فده مقطع مش بيتكتب أصلًا،
    # ووجود RELRO جواه معناه إن القراءة غلط) وإن النهاية مابتعديش المقطع.
    for start, end in relros:
        if end % PAGE_16K == 0:
            continue
        holders = [
            (load_start, load_end, writable)
            for load_start, load_end, writable in loads
            if load_start <= start and end <= load_end
        ]
        if not holders:
            problems.append(f"PT_GNU_RELRO [0x{start:x},0x{end:x}] بره أي PT_LOAD")
            continue
        if not any(writable for _s, _e, writable in holders):
            problems.append(f"PT_GNU_RELRO [0x{start:x},0x{end:x}] جوّه مقطع مش قابل للكتابة")
            continue
        if not any(end == load_end for _s, load_end, _w in holders):
            problems.append(f"PT_GNU_RELRO end=0x{end:x} مش على حد 0x4000 ولا نهاية LOAD")
    return problems


def _elf_sections(blob: bytes) -> list[tuple[int, int, int, int]]:
    """(name_off, type, offset, size) لكل سكشن، أو ليستة فاضية."""
    if len(blob) < 0x40 or blob[:4] != b"\x7fELF" or blob[4] != 2:
        return []
    shoff = int.from_bytes(blob[0x28:0x30], "little")
    shentsize = int.from_bytes(blob[0x3A:0x3C], "little")
    shnum = int.from_bytes(blob[0x3C:0x3E], "little")
    if shoff == 0 or shentsize < 64 or shnum == 0:
        return []
    out: list[tuple[int, int, int, int]] = []
    for index in range(shnum):
        base = shoff + index * shentsize
        if base + 64 > len(blob):
            return []
        name = int.from_bytes(blob[base:base + 4], "little")
        kind = int.from_bytes(blob[base + 4:base + 8], "little")
        offset = int.from_bytes(blob[base + 0x18:base + 0x20], "little")
        size = int.from_bytes(blob[base + 0x20:base + 0x28], "little")
        link = int.from_bytes(blob[base + 0x28:base + 0x2C], "little")
        out.append((name, kind, offset, size, link))
    return out


def _dynamic_symbols(blob: bytes) -> tuple[set[str], set[str]]:
    """(المعرّفة، المطلوبة) من .dynsym. أسماء بس، من غير أي أدوات خارجية."""
    sections = _elf_sections(blob)
    if not sections:
        return set(), set()
    # .dynsym = 11، .dynstr = 3
    dynsym = next((sec for sec in sections if sec[1] == 11), None)
    if dynsym is None:
        return set(), set()
    # sh_link بتاع .dynsym هو رقم السكشن اللي فيه الأسماء، مش رابط عكسي.
    link = dynsym[4]
    strtab = sections[link] if 0 < link < len(sections) else None
    if strtab is None or strtab[1] != 3:
        strtab = next((sec for sec in sections if sec[1] == 3), None)
    if strtab is None:
        return set(), set()
    _, _, sym_off, sym_size, _ = dynsym
    _, _, str_off, str_size, _ = strtab
    strings = blob[str_off:str_off + str_size]
    defined: set[str] = set()
    undefined: set[str] = set()
    count = sym_size // 24
    for index in range(1, count):
        base = sym_off + index * 24
        if base + 24 > len(blob):
            break
        name_off = int.from_bytes(blob[base:base + 4], "little")
        shndx = int.from_bytes(blob[base + 6:base + 8], "little")
        if name_off == 0 or name_off >= len(strings):
            continue
        end = strings.find(b"\x00", name_off)
        name = strings[name_off:end if end != -1 else len(strings)].decode(
            "utf-8", "ignore"
        )
        if not name:
            continue
        if shndx == 0:
            undefined.add(name)
        else:
            defined.add(name)
    return defined, undefined


def undefined_required(blob: bytes) -> set[str]:
    """الرموز المطلوبة بشكل GLOBAL (bind=1) بس.

    الـweak (bind=2) مش شرط تتحل — اللينكر بيقبل غيابها ويسيبها صفر. عشان كده
    فحص التغطية لازم يقرا الربط، وإلا بيبلّغ عن نواقص مش موجودة.
    """
    sections = _elf_sections(blob)
    if not sections:
        return set()
    dynsym = next((sec for sec in sections if sec[1] == 11), None)
    if dynsym is None:
        return set()
    link = dynsym[4]
    strtab = sections[link] if 0 < link < len(sections) else None
    if strtab is None or strtab[1] != 3:
        strtab = next((sec for sec in sections if sec[1] == 3), None)
    if strtab is None:
        return set()
    _, _, sym_off, sym_size, _ = dynsym
    _, _, str_off, str_size, _ = strtab
    strings = blob[str_off:str_off + str_size]
    required: set[str] = set()
    for index in range(1, sym_size // 24):
        base = sym_off + index * 24
        if base + 24 > len(blob):
            break
        name_off = int.from_bytes(blob[base:base + 4], "little")
        info = blob[base + 4]
        shndx = int.from_bytes(blob[base + 6:base + 8], "little")
        if name_off == 0 or name_off >= len(strings) or shndx != 0:
            continue
        if (info >> 4) != 1:  # STB_GLOBAL
            continue
        end = strings.find(b"\x00", name_off)
        name = strings[name_off:end if end != -1 else len(strings)].decode(
            "utf-8", "ignore"
        )
        if name:
            required.add(name)
    return required


def symbol_gaps(staged: dict[str, bytes]) -> list[str]:
    """رموز libavcodec محتاجها من مكتبات WebP ومش موجودة في النسخ المشحونة."""
    codec = staged.get("libavcodec61.so")
    if codec is None:
        return []
    _, wanted = _dynamic_symbols(codec)
    have: set[str] = set()
    for lib in ("libwebp.so", "libwebpmux.so", "libsharpyuv.so"):
        blob = staged.get(lib)
        if blob is None:
            continue
        defined, _ = _dynamic_symbols(blob)
        have |= defined
    # الرمز بيدور على المكتبات التلاتة كلها مع بعض، زي ما اللينكر بيعمل:
    # WebPEncode في libwebp وWebPMux* في libwebpmux، والكودك بيطلب الاتنين.
    missing = sorted(
        symbol for symbol in wanted
        if symbol.startswith("WebP") and symbol not in have
    )
    if not missing:
        return []
    return ["رموز WebP ناقصة: " + ", ".join(missing[:8])]


def elf_search_paths(blob: bytes) -> dict[int, list[str]]:
    """DT_RPATH (15) وDT_RUNPATH (29) في ملف ELF.

    الفرق مهم: RPATH بيتقرا قبل LD_LIBRARY_PATH، وRUNPATH بعده. يعني RPATH
    ممكن يغيّر نسخة المكتبة اللي بتتحمّل، وRUNPATH لأ. المكتبات الجاهزة عندنا
    فيها RUNPATH على مسار Termux مش موجود في التطبيق، فمابيأثرش — بس لازم
    يفضل RUNPATH، وده اللي الفحص بيتأكد منه.
    """
    table = _strtab(blob)
    if table is None:
        return {}
    strtab_off, _size, entries = table
    found: dict[int, list[str]] = {}
    for tag, val, _entry_off in entries:
        if tag not in (15, 29):
            continue
        start = strtab_off + val
        end = blob.index(b"\x00", start)
        found.setdefault(tag, []).append(
            blob[start:end].decode("utf-8", "replace")
        )
    return found


def search_path_problems(staged: dict[str, bytes]) -> list[str]:
    """RPATH ممنوع: بياخد أولوية على LD_LIBRARY_PATH ويغيّر نسخة المكتبة."""
    problems: list[str] = []
    for name, blob in sorted(staged.items()):
        paths = elf_search_paths(blob)
        if 15 in paths:
            problems.append(f"{name}: DT_RPATH={paths[15]} (لازم RUNPATH)")
    return problems


def report_search_paths(staged: dict[str, bytes]) -> None:
    seen: dict[str, int] = {}
    for blob in staged.values():
        for entries in elf_search_paths(blob).get(29, []):
            seen[entries] = seen.get(entries, 0) + 1
    for path, count in sorted(seen.items()):
        print(f"  DT_RUNPATH في {count} مكتبة: {path} (بيتقرا بعد LD_LIBRARY_PATH)")


def verneed_problems(staged: dict[str, bytes]) -> list[str]:
    """مكتبة بتطلب إصدارًا مرقّمًا من رمز في مكتبة WebP.

    مكتبات WebP اللي بنبنيها مابتعرّفش إصدارات (version definitions)، فلو
    libavcodec بيطلب مثلًا WebPEncode@LIBWEBP_7 التحميل بيفشل. الفحص ده بيقرا
    .gnu.version_r ويطبع كل مكتبة بيطلب منها إصدارات، عشان يبان في اللوج إن
    مفيش اعتماد على إصدارات WebP.
    """
    webp_names = ("libwebp", "libwebpmux", "libsharpyuv")
    problems: list[str] = []
    for name, blob in sorted(staged.items()):
        for needed in elf_verneed(blob):
            base = needed.split("/")[-1]
            if base.startswith(webp_names):
                problems.append(f"{name} بيطلب إصدارات مرقّمة من {base}")
    return problems


def webp_override_problems() -> list[str]:
    """المكتبات التلاتة لازم تطلب بعضها بأسماء بسيطة.

    libwebpmux -> libwebp وlibwebp -> libsharpyuv. لو المرجع مرقّم، يبقى
    الملف اللي بيتشحن مش هو اللي اتبنى (أو التحضير رجع لنسخ الـAAR).
    """
    problems: list[str] = []
    for name, wanted in (
        ("libwebpmux.so", "libwebp.so"),
        ("libwebp.so", "libsharpyuv.so"),
    ):
        path = OUT_DIR / name
        if not path.is_file():
            continue
        needed = elf_needed(path.read_bytes())
        if wanted not in needed:
            problems.append(f"{name}: مش بيطلب {wanted} (DT_NEEDED={needed[:6]})")
    return problems


def report_verneed(staged: dict[str, bytes]) -> None:
    """سطر واحد في اللوج: مين بيطلب إصدارات ومين لأ."""
    for name, blob in sorted(staged.items()):
        names = [entry.split("/")[-1] for entry in elf_verneed(blob)]
        if names:
            print(f"  VERNEED {name}: " + ", ".join(names[:6]))


def elf_min_load_align(blob: bytes) -> int:
    """أصغر p_align بين مقاطع PT_LOAD، أو 0 لو الملف مش ELF64 متوقع.

    أندرويد 15 والأجهزة بصفحات 16 ك.ب بترفض تحميل مكتبة مقاطعها مش متوافقة
    مع 0x4000، والتطبيق بيفشل عند التشغيل مش عند البناء. الفحص هنا بيحوّل
    المشكلة لخطأ بناء واضح بدل انهيار على جهاز المستخدم.
    """
    if len(blob) < 0x40 or blob[:4] != b"\x7fELF" or blob[4] != 2:
        return 0
    phoff = int.from_bytes(blob[0x20:0x28], "little")
    phentsize = int.from_bytes(blob[0x36:0x38], "little")
    phnum = int.from_bytes(blob[0x38:0x3A], "little")
    if phentsize < 56 or phnum == 0 or phoff + phentsize * phnum > len(blob):
        return 0
    smallest = 0
    for index in range(phnum):
        base = phoff + index * phentsize
        if int.from_bytes(blob[base:base + 4], "little") != 1:  # PT_LOAD
            continue
        align = int.from_bytes(blob[base + 0x30:base + 0x38], "little")
        if smallest == 0 or align < smallest:
            smallest = align
    return smallest


def _dynstr_refs(blob: bytes) -> set[int]:
    """كل الإزاحات اللي بتشاور على نص في .dynstr.

    المصدر: مدخلات .dynamic اللي قيمتها إزاحة نص (DT_NEEDED، DT_SONAME،
    DT_RPATH، DT_RUNPATH، وأي فلتر)، وst_name في .dynsym. الكتابة فوق نص
    ممكن تخرّب نص تاني بيبدأ جوّه نفس المدى (جداول النصوص بتشارك اللواحق)،
    فقبل أي تعديل لازم نعرف كل الإزاحات المستعملة.
    """
    refs: set[int] = set()
    table = _strtab(blob)
    if table is None:
        return refs
    _strtab_off, _size, entries = table
    for tag, val, _entry_off in entries:
        if tag in (1, 14, 15, 29):  # NEEDED, SONAME, RPATH, RUNPATH
            refs.add(val)
    for _name, kind, offset, size, link in _elf_sections(blob):
        if kind != 11:  # SHT_DYNSYM
            continue
        cursor = offset
        while cursor + 24 <= offset + size and cursor + 24 <= len(blob):
            refs.add(int.from_bytes(blob[cursor:cursor + 4], "little"))
            cursor += 24
    return refs


ORIGIN = b"$ORIGIN"


def runpath_of(blob: bytes) -> str | None:
    """قيمة DT_RUNPATH في الملف، أو None لو مفيش."""
    table = _strtab(blob)
    if table is None:
        return None
    strtab_off, _size, entries = table
    for tag, val, _entry_off in entries:
        if tag == 29:  # DT_RUNPATH
            start = strtab_off + val
            end = blob.index(b"\0", start)
            return blob[start:end].decode("utf-8", "replace")
    return None


def rpath_of(blob: bytes) -> str | None:
    """قيمة DT_RPATH (الوسم القديم، 15) في الملف، أو None لو مفيش."""
    table = _strtab(blob)
    if table is None:
        return None
    strtab_off, _size, entries = table
    for tag, val, _entry_off in entries:
        if tag == 15:  # DT_RPATH
            start = strtab_off + val
            end = blob.index(b"\0", start)
            return blob[start:end].decode("utf-8", "replace")
    return None


def runpath_problem(blob: bytes) -> str | None:
    """مشكلة مسار البحث في مكتبة واحدة، أو None لو سليمة.

    الشرط اللي على الجهاز: كل مكتبة بتلاقي جيرانها في نفس المجلد. يعني
    DT_RUNPATH = $ORIGIN ومفيش DT_RPATH بيوَدّي مكان تاني.

    الحالة اللي كسرت التطبيق على جهاز حقيقي: مكتبات WebP المبنية عندنا
    بـ16 ك.ب مالهاش أي وسم مسار (لا 15 ولا 29)، فاللينكر مايدوّرش جنبها
    خالص ويقول "library libsharpyuv.so not found" والملف في نفس المجلد.
    الفحص القديم كان بيعتبر «مفيش وسم» = سليم، وده اللي عدّى الملفات دي.
    """
    runpath = runpath_of(blob)
    rpath = rpath_of(blob)
    # أي DT_RPATH مرفوض، حتى لو $ORIGIN: الوسم ده قديم، وجوده معناه إن
    # المكتبة اتلينكت بـ--disable-new-dtags، وساعتها RPATH بيسبق
    # LD_LIBRARY_PATH في البحث ويلغي ترتيب البحث اللي بنعتمد عليه.
    if rpath is not None:
        return "DT_RPATH = " + rpath + " (مرفوض: المفروض DT_RUNPATH = $ORIGIN ومفيش RPATH)"
    if runpath is None:
        return "مفيش DT_RUNPATH ولا DT_RPATH: المكتبة مالهاش مسار تدوّر فيه على اللي جنبها"
    if runpath is not None and runpath != "$ORIGIN":
        return "DT_RUNPATH = " + runpath + " (المفروض $ORIGIN)"
    return None


def patch_names(blob: bytearray, mapping: dict[str, str]) -> bytearray:
    """بيستبدل أسماء المكتبات في DT_NEEDED/DT_SONAME في نفس المكان.

    الأسماء الجديدة أقصر، فالباقي بيتحشى NUL — مفيش أي إزاحة بتتغيّر.
    """
    table = _strtab(bytes(blob))
    if table is None:
        return blob
    strtab_off, strtab_size, entries = table
    for tag, val, _entry_off in entries:
        if tag in (15, 29):  # DT_RPATH, DT_RUNPATH
            # مسار البحث لازم يتحلّ على الجهاز. الملفات دي جاية من بناء
            # Termux، وRUNPATH بتاعها /data/data/com.termux/files/usr/lib —
            # مسار مش موجود على أي موبايل. واللينكر بيحترم RUNPATH من الملف
            # نفسه، لكنه بيفلتر LD_LIBRARY_PATH لعمليات exec على أندرويد ١٠+،
            # فالتنفيذي كان بيرمي "library libavdevice61.so not found" وهو
            # جنب مكتباته بالظبط. $ORIGIN معناها مجلد التنفيذي نفسه =
            # nativeLibraryDir.
            start = strtab_off + val
            end = blob.index(b"\0", start)
            if end - start < len(ORIGIN):
                raise ValueError("مساحة RUNPATH أصغر من $ORIGIN")
            # نص تاني بيبدأ جوّه المدى؟ الكتابة كانت هتخرّبه.
            shared = sorted(
                ref
                for ref in _dynstr_refs(bytes(blob))
                if val < ref < val + (end - start)
            )
            if shared:
                raise ValueError(
                    "RUNPATH بيتشارك نصه مع إزاحات تانية: "
                    + ", ".join(str(ref) for ref in shared[:5])
                )
            blob[start:end] = ORIGIN + b"\0" * (end - start - len(ORIGIN))
            continue
        if tag not in (1, 14):  # DT_NEEDED, DT_SONAME
            continue
        start = strtab_off + val
        end = blob.index(b"\0", start)
        name = bytes(blob[start:end]).decode("utf-8", "replace")
        new = mapping.get(name)
        if new is None:
            continue
        if len(new) > end - start:
            raise ValueError(f"الاسم الجديد أطول من القديم: {name} -> {new}")
        blob[start:end] = new.encode() + b"\0" * (end - start - len(new))
    return blob


# ------------------------------------------------------------- AAR downloading


def fetch_aar(artifact: str) -> Path:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    dest = CACHE_DIR / f"{artifact}-{VERSION}.aar"
    if dest.exists() and dest.stat().st_size > 0:
        print(f"  كاش: {dest.name} ({dest.stat().st_size:,} بايت)")
        return dest
    url = f"{MAVEN}/{GROUP}/{artifact}/{VERSION}/{artifact}-{VERSION}.aar"
    print(f"  تنزيل: {url}")
    tmp = dest.with_suffix(".part")
    with urllib.request.urlopen(url, timeout=120) as response, open(tmp, "wb") as out:
        shutil.copyfileobj(response, out, length=1 << 20)
    tmp.rename(dest)
    print(f"  خلص: {dest.name} ({dest.stat().st_size:,} بايت)")
    return dest


# ------------------------------------------------------------ library sources


class LibSource:
    """فهرس مكتبات جوّه أرشيفات الـAAR، بيقرا المحتوى عند الطلب."""

    def __init__(self) -> None:
        self._archives: list[zipfile.ZipFile] = []
        self._entries: dict[str, list[str]] = {}  # اسم الملف -> [أرشيف, entry]
        self._cache: dict[str, bytes] = {}
        self._exec_blobs: dict[str, bytes] = {}

    def add_aar(self, aar: Path) -> None:
        outer = zipfile.ZipFile(aar)
        nested = f"jni/{ABI}/libffmpeg.zip.so"
        python = f"jni/{ABI}/libpython.zip.so"
        # الملفات التنفيذية موجودة في حزمة ffmpeg بس. بنحتفظ بيها عشان
        # تتصلّح هي كمان: هي اللي بتطلب المكتبات بالاسم القديم.
        for exe in ("libffmpeg.so", "libffprobe.so"):
            try:
                self._exec_blobs[exe] = outer.read(f"jni/{ABI}/{exe}")
            except KeyError:
                continue
        for name in (nested, python):
            try:
                blob = outer.read(name)
            except KeyError:
                continue
            inner = zipfile.ZipFile(__import__("io").BytesIO(blob))
            self._archives.append(inner)
            for entry in inner.namelist():
                if not entry.startswith("usr/lib/"):
                    continue
                base = entry.rsplit("/", 1)[-1]
                if not base:
                    continue
                self._entries.setdefault(base, []).append(entry)

    @property
    def exec_blobs(self) -> dict[str, bytes]:
        return self._exec_blobs

    @property
    def exec_blob(self) -> bytes:
        return self._exec_blobs["libffmpeg.so"]

    def _read(self, entry: str) -> bytes:
        if entry in self._cache:
            return self._cache[entry]
        for archive in self._archives:
            try:
                info = archive.getinfo(entry)
            except KeyError:
                continue
            data = archive.read(entry)
            # symlink جوّه الzip: المحتوى هو اسم الهدف النسبي.
            mode = info.external_attr >> 16
            if mode and (mode & 0o170000) == 0o120000:
                target = data.decode("utf-8", "replace").strip()
                base = os.path.normpath(
                    os.path.join(os.path.dirname(entry), target)
                )
                data = self._read(base)
            self._cache[entry] = data
            return data
        raise KeyError(entry)

    def resolve(self, soname: str) -> tuple[str, bytes] | None:
        """بيلاقي مكتبة بالاسم: بالظبط، وإلا أول نسخة مرقّمة."""
        entry = (self._entries.get(soname) or [None])[0]
        if entry is None:
            for name in sorted(self._entries):
                if name.startswith(soname + "."):
                    entry = self._entries[name][0]
                    break
        if entry is None:
            return None
        return soname, self._read(entry)


def apply_webp_override(mapping: dict[str, str]) -> list[str]:
    """بيحط نسخ WebP المبنية عندنا مكان نسخ الـAAR، وبيرجّع اللي اتحط.

    بيرفض أي نسخة مش متوافقة مع 16 ك.ب أو ناقصة: السكربت مايبدّلش ملف
    بمكسب مشكوك فيه.

    النسخ دي بتتحط **بعد** حلقة التصحيح، فكانت بتفلت من patch_names وتفضل
    شايلة RUNPATH بتاع Termux (/data/data/com.termux/files/usr/lib). libwebp
    بيحتاج libsharpyuv.so، واللينكر بيحترم RUNPATH بتاع المكتبة نفسها، فكان
    بيقول "library libsharpyuv.so not found: needed by libwebpmux.so" والملف
    موجود جنبه في نفس المجلد. عشان كده بتعدّي على نفس التصحيح هنا.
    """
    if not WEBP_OVERRIDE_DIR.is_dir():
        return []
    replaced: list[str] = []
    for name in WEBP_LIBS:
        source = WEBP_OVERRIDE_DIR / name
        if not source.is_file():
            print(f"  تحذير: {name} مش موجود في {WEBP_OVERRIDE_DIR}")
            continue
        blob = source.read_bytes()
        align = elf_min_load_align(blob)
        if align == 0 or align < 0x4000:
            print(f"  خطأ: {name} في مجلد البناء p_align=0x{align:x}")
            continue
        (OUT_DIR / name).write_bytes(patch_names(bytearray(blob), mapping))
        replaced.append(name)
    return replaced


def build_closure(source: LibSource) -> dict[str, bytes]:
    """قافلة DT_NEEDED الكاملة، مفتاحها اسم الـSONAME."""
    closure: dict[str, bytes] = {}
    missing: list[str] = []
    queue: list[bytes] = [source.exec_blob]
    while queue:
        blob = queue.pop(0)
        for soname in elf_needed(blob):
            if soname in SYSTEM_LIBS or soname in closure:
                continue
            found = source.resolve(soname)
            if found is None:
                missing.append(soname)
                continue
            name, data = found
            closure[name] = data
            queue.append(data)
    if missing:
        print(f"  تحذير: مكتبات مالقيناهاش: {sorted(set(missing))}")
    return closure


# ------------------------------------------------------------------- staging


def stage(check_only: bool) -> int:
    print("ffmpeg jniLibs staging")
    if check_only:
        return check()

    source = LibSource()
    for artifact in ("ffmpeg", "library"):
        source.add_aar(fetch_aar(artifact))

    closure = build_closure(source)
    if not closure:
        print("خطأ: القافلة فاضية")
        return 1

    # أسماء AGP بيقبلها (بتخلص بـ`.so`) + خريطة الاستبدال اللي بتتحقن في الـELF.
    mapping = {name: agp_name(name) for name in closure}
    if len(set(mapping.values())) != len(mapping):
        print("خطأ: في اسمين اتطابقوا بعد التغيير")
        return 1

    if OUT_DIR.exists():
        shutil.rmtree(OUT_DIR)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    total = 0
    for name, data in sorted(closure.items()):
        patched = patch_names(bytearray(data), mapping)
        (OUT_DIR / mapping[name]).write_bytes(patched)
        total += len(patched)
    # نسخ WebP المبنية عندنا بـ16 ك.ب بتحل محل نسخ الـAAR. الأسماء زي ما
    # هي (libwebp.so...) فمفيش تصحيح أسماء مطلوب.
    replaced = apply_webp_override(mapping)
    if replaced:
        print("  WebP: " + ", ".join(replaced) + " من " + str(WEBP_OVERRIDE_DIR))
    else:
        print("  WebP: من الـAAR (مش متوافق مع صفحات 16 ك.ب)")

    # نسخة من الملفات التنفيذية نفسها بأسماء AGP بيقبلها، ومتصحّحة عشان تطلب
    # المكتبات بالأسماء الجديدة. الأصل (libffmpeg.so) بيفضل من الـAAR،
    # والكود بيفضّل النسخة دي لو موجودة.
    for exe, blob in source.exec_blobs.items():
        patched = patch_names(bytearray(blob), mapping)
        out = exe.replace(".so", "_pp.so")
        (OUT_DIR / out).write_bytes(patched)
        total += len(patched)

    # manifest.txt: القايمة اللي اتحطّت فعلًا، وهي المصدر الوحيد للحقيقة
    # لفحص الدمج وفحص الحزمة. قايمة مكتوبة بالإيد بتتقادم بصمت (libexpat.so.1
    # مقابل libexpat1.so)، والقايمة دي بتتكتب من نفس اللي اتحط.
    #
    # وكل اسم فيها بيتحقق قبل ما يتكتب: ملف حقيقي (مش سيملينك)، أكبر من 256
    # بايت، وأوله ماجيك ELF. اسم بيعدّي على غير ما يتحقق منه بيخلّي فحص
    # الحزمة يقارن بأرقام غلط. الأخطاء كلها بتتجمع وتتطبع مرة واحدة، عشان
    # اللي بيقرا اللوج يشوف كل الناقص مش أول واحد بس.
    # أسماء اللي اتحط فعلًا. لازم تتعرّف **قبل** فحص الـRUNPATH: الفحص
    # بيقرا القايمة دي، وكانت بتتعرف بعده، فالسكربت كان بيرمي
    # UnboundLocalError في كل تشغيل قبل ما يوصل للمانيفست.
    staged_names = sorted(p.name for p in OUT_DIR.iterdir() if p.name.endswith(".so"))
    magic = b"\x7fELF"

    # شرط نهائي: كل مكتبة في المجلد لازم RUNPATH بتاعها $ORIGIN، ومفيش
    # RPATH بيوَدّي مكان تاني. أي واحدة بتفلت (زي نسخ WebP اللي كانت بتتحط
    # بعد التصحيح) بتفشل على الجهاز برسالة "library X not found" والملف
    # جنبها. «مفيش وسم مسار خالص» فشل كمان، مش نجاح.
    path_problems: list[str] = []
    for name in staged_names:
        problem = runpath_problem((OUT_DIR / name).read_bytes())
        if problem is not None:
            path_problems.append(name + ": " + problem)
    if path_problems:
        for problem in path_problems:
            print("  خطأ: " + problem)
        return 1

    manifest = OUT_DIR.parent / "manifest.txt"
    manifest_problems: list[str] = []
    if not staged_names:
        manifest_problems.append("مفيش أي مكتبة .so في مجلد التحضير")
    for name in staged_names:
        path = OUT_DIR / name
        if path.is_symlink():
            manifest_problems.append(name + ": سيملينك، مش ملف حقيقي")
            continue
        if not path.is_file():
            manifest_problems.append(name + ": مش ملف عادي")
            continue
        size = path.stat().st_size
        if size < 256:
            manifest_problems.append(name + ": " + str(size) + " بايت (أقل من 256)")
            continue
        with path.open("rb") as handle:
            head = handle.read(4)
        if head != magic:
            manifest_problems.append(name + ": مش ELF (الماجيك " + repr(head) + ")")
    if manifest_problems:
        for problem in manifest_problems:
            print("خطأ: " + problem)
        return 1
    manifest.write_text("\n".join(staged_names) + "\n", encoding="utf-8")
    print(f"  manifest: {manifest} ({len(staged_names)} اسم، كلها ELF)")

    # تحقق: كل DT_NEEDED لكل مكتبة مكتوبة لازم يتحل من المخرَج أو يكون نظام.
    staged = {p.name for p in OUT_DIR.iterdir()}
    unresolved: list[tuple[str, str]] = []
    for path in sorted(OUT_DIR.iterdir()):
        for soname in elf_needed(path.read_bytes()):
            if soname in SYSTEM_LIBS or soname in staged:
                continue
            unresolved.append((path.name, soname))

    print(f"  مكتبات: {len(staged)}  حجم خام: {total / 1048576:.1f} م.ب")
    for path in sorted(OUT_DIR.iterdir(), key=lambda p: -p.stat().st_size)[:5]:
        print(f"    {path.name:28s} {path.stat().st_size / 1048576:6.2f} م.ب")
    if unresolved:
        for lib, soname in unresolved:
            print(f"خطأ: {lib} محتاج {soname} ومش موجود في المخرَج")
        return 1
    blobs = {p.name: p.read_bytes() for p in OUT_DIR.iterdir()}
    gaps = symbol_gaps(blobs)
    if gaps:
        for gap in gaps:
            print(f"خطأ: {gap}")
        return 1
    # مفيش مكتبة بتطلب إصدارات مرقّمة من مكتبات WebP: النسخ المبنية عندنا
    # مابتعرّفش إصدارات، فأي طلب زي ده معناه فشل تحميل على الجهاز.
    report_verneed(blobs)
    report_search_paths(blobs)
    versioned = (
        verneed_problems(blobs)
        + webp_override_problems()
        + search_path_problems(blobs)
    )
    if versioned:
        for problem in versioned:
            print(f"خطأ: {problem}")
        return 1
    status = report_alignment()
    if status:
        return status
    print(f"  المخرَج: {OUT_DIR}")
    print("  كل DT_NEEDED بيتحل من المخرَج أو من مكتبات النظام")
    return 0


def report_alignment() -> int:
    """مكتبات مش متوافقة مع صفحات 16 ك.ب.

    الافتراضي: تحذير واضح والمخرَج بيكمّل، لأن الملفات دي جاية جاهزة من
    الـAAR ومش بنقدر نعيد بناءها هنا، والفشل الصامت هو المشكلة مش التحذير.
    مع --strict-align (أو SAFI_STRICT_ALIGN=1) بيرجع كود فشل عشان الـCI
    يوقّف النشر بدل ما يشحن مكتبة مش هتتحمّل على أندرويد 15.
    """
    problems = alignment_problems()
    if not problems:
        return 0
    strict = os.environ.get("SAFI_STRICT_ALIGN") == "1"
    for name, align in problems:
        line = f"{name} p_align=0x{align:x} وأقل مسموح 0x4000"
        print(("خطأ: " if strict else "تحذير: ") + line)
    print(
        "  المكتبات دي بتتحمّل على أجهزة بصفحات 4 ك.ب بس. على جهاز بصفحات "
        "16 ك.ب (أندرويد 15 على أجهزة معينة) تحميلها بيفشل، وبالتالي "
        "libavcodec كله."
    )
    print("  الحل: scripts/build_webp_16k.sh بيبني النسخ التلاتة دي بـ0x4000، "
          "وسكربت التحضير بيستعملها بدل نسخ الـAAR.")
    return 1 if strict else 0


def alignment_problems() -> list[tuple[str, int]]:
    """مكتبات مش متوافقة مع صفحات 16 ك.ب.

    ملاحظة: libc++_shared.so مابيجيش من قافلة ffmpeg (هو في SYSTEM_LIBS)،
    وبيتحط هنا بالسكربت stage_libcxx.py قبل البناء. فوجوده مقصود — اللي
    بيتفحص هو محاذاته وتخطيطه زي أي مكتبة تانية.
    """
    problems: list[tuple[str, int]] = []
    if not OUT_DIR.is_dir():
        return problems
    for path in sorted(OUT_DIR.iterdir()):
        align = elf_min_load_align(path.read_bytes())
        if align != 0 and align < 0x4000:
            problems.append((path.name, align))
            continue
        # فحص أوسع: التوافق والـRELRO، مش الـalign لوحده.
        for problem in elf_layout_problems(path.read_bytes()):
            problems.append((path.name + ": " + problem, align))
    return problems


def check() -> int:
    """يتأكد إن المخرَج موجود وكامل من غير ما يعيد التنزيل."""
    if not OUT_DIR.is_dir():
        print(f"خطأ: مفيش مخرَج في {OUT_DIR}")
        return 1
    staged = {p.name for p in OUT_DIR.iterdir()}
    unresolved: list[tuple[str, str]] = []
    for path in sorted(OUT_DIR.iterdir()):
        for soname in elf_needed(path.read_bytes()):
            if soname in SYSTEM_LIBS or soname in staged:
                continue
            unresolved.append((path.name, soname))
    total = sum(p.stat().st_size for p in OUT_DIR.iterdir())
    print(f"  مكتبات: {len(staged)}  حجم خام: {total / 1048576:.1f} م.ب")
    if unresolved:
        for lib, soname in unresolved:
            print(f"خطأ: {lib} محتاج {soname} ومش موجود")
        return 1
    blobs = {p.name: p.read_bytes() for p in OUT_DIR.iterdir()}
    report_search_paths(blobs)
    versioned = (
        verneed_problems(blobs)
        + webp_override_problems()
        + search_path_problems(blobs)
    )
    if versioned:
        for problem in versioned:
            print(f"خطأ: {problem}")
        return 1
    status = report_alignment()
    if status:
        return status
    print("  المخرَج كامل")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help="يتأكد من المخرَج الموجود بدل ما يبني من جديد",
    )
    parser.add_argument(
        "--strict-align",
        action="store_true",
        help="يفشل لو فيه مكتبة مش متوافقة مع صفحات 16 ك.ب",
    )
    args = parser.parse_args()
    if args.strict_align:
        os.environ["SAFI_STRICT_ALIGN"] = "1"
    return stage(check_only=args.check)


if __name__ == "__main__":
    sys.exit(main())
