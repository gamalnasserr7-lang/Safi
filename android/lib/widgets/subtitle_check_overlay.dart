import 'package:material_ui/material_ui.dart';

import 'waiting_overlay.dart';

/// بلوك البحث عن ترجمة: مموّه في نص الشاشة، من نفس عيلة «بنجهّز الفيديو».
///
/// ده انتظار مش سؤال: بيفضل ظاهر لحد ما الإجابة توصل (لغات، أو «مفيش
/// ترجمة»)، وبعدها بيقفل لوحده. مفيش أي زرار هنا.
class SubtitleCheckOverlay extends StatelessWidget {
  const SubtitleCheckOverlay({super.key});

  @override
  Widget build(BuildContext context) =>
      const WaitingOverlay(label: 'استنى شوية… بندوّر على ترجمة ولا لا');
}
