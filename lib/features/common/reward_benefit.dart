import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api/api.dart';
import '../../core/files.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/overlays.dart';
import 'banner_frame.dart';
import 'image_lightbox.dart';

// features/rewards/benefit.ts, RewardPicture.tsx and useRewardPicture.ts: what a reward gives (a percent, or a
// price in lei when it has a fixed price), and the picture of an offer.

const fixedPrice = 'fixed_price';

/// "30", "27,50": an amount without its currency, for the narrow level tiles.
String amount(num value) => NumberFormat(value == value.roundToDouble() ? '#,##0' : '#,##0.00', 'ro').format(value);

/// "30 lei", "27,50 lei".
String lei(num value) => '${amount(value)} lei';

num? _price(Object? v) => v == null || '$v'.isEmpty ? null : num.tryParse('$v');

/// The normal price of a fixed-price reward; null for a percent one.
num? regularPriceOf(Map<String, dynamic> r) => _price(r['regular_price']);

/// "−25%", or "30 lei" for a fixed price.
String benefitLabel(Object? percent, [Object? price]) => _price(price) != null ? lei(_price(price)!) : '−${toInt(percent)}%';

/// rewardFilters.shownPercent: the student's own discount, or the best one the reward offers.
int shownPercent(Map<String, dynamic> r) {
  if (r['my_percent'] != null) return toInt(r['my_percent']);
  return asList(r['levels']).fold<int>(0, (m, t) => toInt(t['percent']) > m ? toInt(t['percent']) : m);
}

/// The student's own price, or the best one the reward offers while it is locked; null for a percent reward.
num? shownPrice(Map<String, dynamic> r) {
  if (regularPriceOf(r) == null) return null;
  if (_price(r['my_price']) != null) return _price(r['my_price']);
  final prices = asList(r['levels']).map((t) => _price(t['price'])).whereType<num>();
  return prices.isEmpty ? null : prices.reduce((a, b) => a < b ? a : b);
}

String shownBenefit(Map<String, dynamic> r) => benefitLabel(shownPercent(r), shownPrice(r));

/// What the card in the wallet gives: the discount bought, or the price (a higher level can only lower it).
String cardBenefit(Map<String, dynamic> r) => benefitLabel(asMap(r['card'])['purchased_percent'] ?? shownPercent(r), shownPrice(r));

/// What level [level] gets: the best tier at or below it. "–" while it is locked.
String benefitAt(Map<String, dynamic> r, int level) {
  final tiers = asList(r['levels']).where((t) => toInt(t['level']) <= level).toList();
  final prices = tiers.map((t) => _price(t['price'])).whereType<num>();
  if (regularPriceOf(r) != null && prices.isNotEmpty) return amount(prices.reduce((a, b) => a < b ? a : b));
  final percent = tiers.fold<int>(0, (best, t) => toInt(t['percent']) > best ? toInt(t['percent']) : best);
  return percent > 0 ? '$percent%' : '–';
}

/// "30 de zile", "7 zile", "1 zi" (or "30 days" in English).
String daysLabel(int days, [String locale = 'ro']) {
  if (locale == 'en') return days == 1 ? '1 day' : '$days days';
  if (days == 1) return '1 zi';
  final last = days % 100;
  return days == 0 || (last >= 1 && last <= 19) ? '$days zile' : '$days de zile';
}

/// "3 folosiri pe card", "folosiri nelimitate".
String usesLabel(Object? uses) => uses == null ? 'folosiri nelimitate' : toInt(uses) == 1 ? '1 folosire pe card' : '${toInt(uses)} folosiri pe card';

/// An amount typed by hand ("27,5" or "27.5"); null when it is not one with at most two decimals.
num? parseLei(String text) => RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(text.trim()) ? num.parse(text.trim().replaceAll(',', '.')) : null;

/// The levels of a fixed price from what was typed (an empty level keeps the price of the one below), or what is wrong.
({String? error, num? regular, List<Map<String, Object>> levels}) readPrices(String regular, Map<int, String> typed) {
  ({String? error, num? regular, List<Map<String, Object>> levels}) wrong(String error) => (error: error, regular: null, levels: const []);
  final normal = parseLei(regular);
  if (normal == null || normal <= 0) return wrong('Scrie prețul normal, fără reducere (de exemplu 35 sau 35,50).');
  final levels = <Map<String, Object>>[];
  num? below;
  int? belowLevel;
  for (final level in typed.keys.toList()..sort()) {
    if (typed[level]!.trim().isEmpty) continue;
    final price = parseLei(typed[level]!);
    if (price == null) return wrong('Prețul la nivelul $level nu e corect (de exemplu 30 sau 27,50).');
    if (price >= normal) return wrong('Prețul la nivelul $level trebuie să fie mai mic decât cel normal.');
    if (below != null && price > below) return wrong('Prețul la nivelul $level nu poate fi mai mare decât la nivelul $belowLevel.');
    levels.add({'level': level, 'price': price});
    below = price;
    belowLevel = level;
  }
  return levels.isEmpty ? wrong('Scrie prețul la cel puțin un nivel.') : (error: null, regular: normal, levels: levels);
}

/// The percent a price means against the normal one, for the hint under it; null while it is not lower.
int? priceDiscount(String price, String regular) {
  final own = parseLei(price), normal = parseLei(regular);
  if (own == null || normal == null || own >= normal) return null;
  final percent = ((1 - own / normal) * 100).round();
  return percent < 1 ? 1 : percent;
}

/// A stored amount as it is typed: "27,5".
String typedAmount(Object? v) => _price(v) == null ? '' : '${_price(v)}'.replaceFirst(RegExp(r'\.0+$'), '').replaceAll('.', ',');

/// What level [level] pays, for the form; empty where it keeps the one below.
String typedPrice(List<Map<String, dynamic>> levels, int level) => typedAmount(levels.where((t) => toInt(t['level']) == level).firstOrNull?['price']);

/// Unlimited uses need an end: a bought card keeps working after the offer is stopped.
const unlimitedNeedsEnd = 'La folosiri nelimitate, cardul trebuie să expire: completează „Valabil (zile)” sau data de final.';

/// The limits of a card, as the server takes them; null when they are fine (an empty box means "no limit").
String? rewardLimitsProblem({required String uses, required String days, required String daily}) {
  bool bad(String text, int max) => text.trim().isNotEmpty && !((int.tryParse(text.trim()) ?? 0) >= 1 && int.parse(text.trim()) <= max);
  if (bad(uses, 100)) return 'Folosirile pe card trebuie să fie între 1 și 100.';
  if (bad(days, 365)) return 'Valabilitatea trebuie să fie între 1 și 365 de zile.';
  if (bad(daily, 50)) return 'Folosirile pe zi trebuie să fie între 1 și 50.';
  return null;
}

/// RewardPicture: an offer's picture in the shape it was framed in (16:9). Tapping it opens the whole picture.
class RewardPicture extends StatelessWidget {
  const RewardPicture({super.key, required this.src, this.original, required this.title, this.radius = 20});
  final String src, title;
  /// The whole picture; empty when it was never framed, so the cut is all of it.
  final String? original;
  final double radius;
  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 16 / 9,
        child: LayoutBuilder(builder: (_, c) => PaCover(
              tone: CoverTone.amber, height: c.maxHeight, seed: title, banner: src, radius: radius,
              child: BannerZoom(src: (original ?? '').isNotEmpty ? original : src, title: title, bottom: 12),
            )),
      );
}

/// useRewardPicture: the picture of an offer's form, framed as an event's banner, framed again or taken out.
class RewardPictureController extends ChangeNotifier {
  RewardPictureController(Map<String, dynamic>? start)
      : image = str(start?['image_url']),
        original = str(start?['image_original']);
  String image, original;
  bool uploading = false, _gone = false;

  @override
  void dispose() { _gone = true; super.dispose(); }

  /// Only a file of ours can be read and framed again; an admin's link to another site cannot.
  bool get canReframe => (original.isNotEmpty ? original : image).contains('/uploads/');

  Future<void> _run(Future<FramedBanner?> Function() work) async {
    uploading = true;
    notifyListeners();
    try {
      final framed = await work();
      // Null: the framing was closed, so the picture stays as it was.
      if (framed != null) { image = framed.bannerImage; original = framed.bannerOriginal; }
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty ? e.message : 'Nu am putut încărca imaginea.', error: true);
    } finally {
      uploading = false;
      if (!_gone) notifyListeners();
    }
  }

  Future<void> pick() async {
    final file = await pickFile(images: true);
    if (file != null && !_gone) await _run(() => uploadBanner(file, (_) {}, offer: true));
  }

  Future<void> reframe() => _run(() => reframeBanner(bannerImage: image, bannerOriginal: original, onProgress: (_) {}, offer: true));

  void clear() { image = ''; original = ''; notifyListeners(); }
}
