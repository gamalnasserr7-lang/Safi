/// حجم صفحة البحث وسقفها.
///
/// المحرك بيرجّع نتايج بحث بطلب واحد لكل صفحة، وكل ما الرقم يكبر الطلب
/// بيبطأ. عشان كده الصفحة صغيرة والسقف محدود: المستخدم بيلاقي اللي عايزه
/// في أول صفحتين، والقايمة مابتكبرش لمالا نهاية.
const int searchPageSize = 20;

/// أقصى عدد نتايج بيتم طلبه في المرة الواحدة، وبالتالي أقصى قايمة.
const int searchMaxResults = 60;

/// الرقم اللي بيتبعت للمحرك في «هات كمان»: الحالي + صفحة، في حدود السقف.
int nextSearchLimit(int current) {
  if (current >= searchMaxResults) return searchMaxResults;
  final wanted = current + searchPageSize;
  return wanted > searchMaxResults ? searchMaxResults : wanted;
}

/// القايمة خلصت؟
///
/// «أقل من اللي طلبناه» لوحدها مش دليل كفاية: المحرك بيسقط عناصر مكسورة من
/// القايمة وبيرجّع ١٧ من ٢٠ ولسه فيه باقي. عشان كده بنحتاج صفحتين قصيرتين
/// ورا بعض، أو سقف، أو رد فاضي. صفحة قصيرة واحدة بتسيب «هات كمان» شغال.
bool searchExhausted({
  required int returned,
  required int wanted,
  int shortStreak = 1,
}) {
  if (returned <= 0) return true;
  if (wanted >= searchMaxResults) return true;
  return returned < wanted && shortStreak >= 2;
}
