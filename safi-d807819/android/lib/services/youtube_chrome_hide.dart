/// إخفاء هيكل يوتيوب جوّه المتصفح الداخلي.
///
/// ده تجميل بيعتمد على أسماء عناصر يوتيوب (ytm-masthead وشريط التنقّل
/// ورفوف الريلز). لو يوتيوب غيّرت الأسماء دي، الهيكل بيرجع يبان من تاني
/// ومايحصلش أي عطل: الصفحة بتشتغل عادي، وده الفرق بين إخفاء شكلي وقرار
/// في الكود.
///
/// القرار اللي بيتحكم في إيه اللي يتفتح أصلًا موجود في `browser_policy.dart`
/// وهو على شكل العنوان مش على شكل الصفحة، فده اللي بيتحكم في المحتوى.
const String hideYoutubeChromeScript = r"""
(function () {
  var css = [
    'ytm-masthead',
    'ytm-pivot-bar-renderer',
    'ytm-reel-shelf-renderer',
    'ytm-reel-item-renderer',
    'ytm-guide-entry-renderer',
    'ytm-chip-cloud-partial',
    'tp-yt-app-drawer',
    'ytm-menu-renderer',
    'ytm-statement-banner-renderer'
  ].join(',') + '{ display: none !important; }';
  var id = 'safi-hide-youtube-chrome';
  var tag = document.getElementById(id);
  if (!tag) {
    tag = document.createElement('style');
    tag.id = id;
    (document.head || document.documentElement).appendChild(tag);
  }
  tag.textContent = css;
})();
""";
