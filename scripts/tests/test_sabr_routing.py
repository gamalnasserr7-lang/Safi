"""قرار عميل يوتيوب: الحراسة على مستوى المصدر.

المنطق نفسه اتنقل لـ`YoutubeClientRouting` وليه اختبار JVM
(android/app/src/test/.../YoutubeClientRoutingTest.kt) بيتشغّل في CI.
الاختبار ده بيحرس الحاجة اللي مالهاش لازمة تتكرر: إن القرار مايرجعش
يتكتب جوه بناء أمر المحرك، وإن العميل اللي بيتثبّت مايبقاش SABR-only.

مش بينفّذ Kotlin — مفيش gradle على الماكينة دي. اللي بيشغّل السلوك هو
اختبار الـJVM في CI؛ اللي هنا بيمنع الانحدار في نفس اللحظة على المصدر.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PLUGIN = ROOT / "android/android/app/src/main/kotlin/com/safi/safi_app/YtdlpPlugin.kt"
ROUTING = ROOT / "android/android/app/src/main/kotlin/com/safi/safi_app/YoutubeClientRouting.kt"
ROUTING_TEST = (
    ROOT
    / "android/android/app/src/test/kotlin/com/safi/safi_app/YoutubeClientRoutingTest.kt"
)


def read(path: Path) -> str:
    assert path.exists(), f"missing {path}"
    return path.read_text(encoding="utf-8")


class SabrRoutingTest(unittest.TestCase):
  def test_routing_object_exists_with_the_guarantees(self) -> None:
      source = read(ROUTING)
      # العملاء الممنوعين: الاتنين اللي يوتيوب حطّتهم على SABR.
      assert re.search(r'sabrOnly[^=]*=\s*setOf\("ios",\s*"ios_music"\)', source), source
      # السلسلة الاحتياطية: عملاء لسه بيرجّعوا روابط.
      assert 'fallbackChain: String = "android_vr,tv"' in source, source
      # القرار: SABR-only بيروح للسلسلة، مش يتساب ومش يتشال.
      assert "fun pinnedClient(" in source, source
      assert "return fallbackChain" in source, source
      # المحاولة التانية مرة واحدة.
      assert "fun shouldRetryOnce(" in source, source
      assert "!retried" in source, source


  def test_plugin_delegates_instead_of_inlining_the_decision(self) -> None:
      plugin = read(PLUGIN)
      # القرار القديم المتكتب جوه بناء الأمر مايرجعش.
      assert "clientLabel.lowercase() in sabrOnlyClients" not in plugin
      assert "youtube:player_client=" in plugin  # التثبيت نفسه لسه موجود
      # التثبيت بيمر من الدالة المتختبرة.
      assert "YoutubeClientRouting.pinnedClient(clientLabel)" in plugin
      assert "YoutubeClientRouting.shouldRetryOnce(" in plugin
      # وإعادة المحاولة نفسها لسه بتحصل بمحاولة واحدة معلّمة.
      assert "retried = true" in plugin


  def test_routing_test_covers_the_three_cases(self) -> None:
      test = read(ROUTING_TEST)
      assert "pinnedClient(\"ios\")" in test
      assert "shouldRetryOnce(true" in test
      assert "sabrOnly" in test


if __name__ == "__main__":
    unittest.main()
