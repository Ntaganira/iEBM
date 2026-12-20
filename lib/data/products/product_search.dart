import '../../models/models.dart';

class ProductMatch {
  final Item item;
  final double score;
  final String matchedField;

  const ProductMatch({
    required this.item,
    required this.score,
    required this.matchedField,
  });
}

class ProductSearchEngine {
  static final RegExp _separator = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
  static final RegExp _spaces = RegExp(r'\s+');

  static String normalize(String value) {
    final cleaned = value.toLowerCase().replaceAll(_separator, ' ').trim();
    return cleaned.isEmpty ? '' : cleaned.replaceAll(_spaces, ' ');
  }

  static String compact(String value) =>
      value.toLowerCase().replaceAll(_separator, '');

  static List<String> tokenize(String value) {
    final normalized = normalize(value);
    if (normalized.isEmpty) return const [];
    final seen = <String>{};
    final result = <String>[];
    for (final token in normalized.split(' ')) {
      if (token.isNotEmpty && seen.add(token)) result.add(token);
    }
    return result;
  }

  static List<String> tokensForItem(Item item) => tokenize(
        '${item.itemNm} ${item.itemCd} ${item.bcd} ${item.partNo} ${item.batchNo} '
        '${item.aliases.join(' ')}',
      );

  static List<ProductMatch> rank(
    Iterable<Item> items,
    String query, {
    int limit = 30,
  }) {
    final qNorm = normalize(query);
    final qCompact = compact(query);
    if (qNorm.isEmpty || qCompact.isEmpty) return const [];
    final qTokens = tokenize(query);
    final matches = <ProductMatch>[];
    for (final item in items) {
      final match = _score(item, qNorm, qCompact, qTokens);
      if (match != null) matches.add(match);
    }
    matches.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.item.itemNm.toLowerCase().compareTo(b.item.itemNm.toLowerCase());
    });
    return matches.length <= limit ? matches : matches.sublist(0, limit);
  }

  static ProductMatch? _score(
    Item item,
    String qNorm,
    String qCompact,
    List<String> qTokens,
  ) {
    ProductMatch? best;
    void consider(double score, String field) {
      if (best == null || score > best!.score) {
        best = ProductMatch(item: item, score: score, matchedField: field);
      }
    }

    final codeNorm = compact(item.itemCd);
    final bcdNorm = compact(item.bcd);
    final partNorm = compact(item.partNo);
    final nameNorm = normalize(item.itemNm);
    final nameCompact = compact(item.itemNm);
    final aliasTokens = <String>[];

    if (bcdNorm.isNotEmpty) {
      if (bcdNorm == qCompact) {
        consider(1300, 'Barcode');
      } else if (bcdNorm.contains(qCompact)) {
        consider(820 + 120 * qCompact.length / bcdNorm.length, 'Barcode');
      } else {
        final similarity = _similarity(bcdNorm, qCompact);
        if (similarity >= 0.8) consider(720 * similarity, 'Barcode');
      }
    }

    if (codeNorm.isNotEmpty) {
      if (codeNorm == qCompact) {
        consider(1250, 'Item code');
      } else if (codeNorm.startsWith(qCompact)) {
        consider(900 + 100 * qCompact.length / codeNorm.length, 'Item code');
      } else if (codeNorm.contains(qCompact)) {
        consider(780 + 100 * qCompact.length / codeNorm.length, 'Item code');
      } else {
        final similarity = _similarity(codeNorm, qCompact);
        if (similarity >= 0.8) consider(700 * similarity, 'Item code');
      }
    }

    if (partNorm.isNotEmpty) {
      if (partNorm == qCompact) {
        consider(1120, 'Part number');
      } else if (partNorm.startsWith(qCompact)) {
        consider(820 + 100 * qCompact.length / partNorm.length, 'Part number');
      } else if (partNorm.contains(qCompact)) {
        consider(740 + 100 * qCompact.length / partNorm.length, 'Part number');
      } else {
        final similarity = _similarity(partNorm, qCompact);
        if (similarity >= 0.8) consider(680 * similarity, 'Part number');
      }
    }

    if (nameNorm.isNotEmpty) {
      if (nameNorm == qNorm) {
        consider(1200, 'Product name');
      } else if (nameCompact == qCompact) {
        consider(1180, 'Product name');
      } else if (nameNorm.contains(qNorm)) {
        consider(800 + 150 * qCompact.length / nameCompact.length, 'Product name');
      } else if (nameCompact.contains(qCompact)) {
        consider(760 + 150 * qCompact.length / nameCompact.length, 'Product name');
      }
    }

    for (final alias in item.aliases) {
      final aliasNorm = normalize(alias);
      if (aliasNorm.isEmpty) continue;
      final aliasCompact = compact(alias);
      aliasTokens.addAll(tokenize(alias));
      if (aliasNorm == qNorm || aliasCompact == qCompact) {
        consider(1190, 'Alias');
      } else if (aliasNorm.contains(qNorm)) {
        consider(790 + 140 * qCompact.length / aliasCompact.length, 'Alias');
      } else if (aliasCompact.contains(qCompact)) {
        consider(750 + 140 * qCompact.length / aliasCompact.length, 'Alias');
      }
    }

    final nameTokens = tokenize(item.itemNm);
    final codeTokens = tokenize(
      '${item.itemCd} ${item.bcd} ${item.partNo} ${item.batchNo}',
    );
    final allTokens = <String>{...nameTokens, ...aliasTokens, ...codeTokens}.toList();
    if (qTokens.isNotEmpty && allTokens.isNotEmpty) {
      var matchedWeight = 0.0;
      var inNameOnly = true;
      var inAliasOnly = true;
      var inCodeOnly = true;
      for (final token in qTokens) {
        final weight = _tokenWeight(token, allTokens);
        if (weight <= 0) {
          inNameOnly = false;
          inAliasOnly = false;
          inCodeOnly = false;
          continue;
        }
        matchedWeight += weight;
        if (!_hasTokenMatch(token, nameTokens)) inNameOnly = false;
        if (!_hasTokenMatch(token, aliasTokens)) inAliasOnly = false;
        if (!_hasTokenMatch(token, codeTokens)) inCodeOnly = false;
      }
      final coverage = matchedWeight / qTokens.length;
      final qualifies = coverage >= 0.5 ||
          (qTokens.length > 4 && matchedWeight >= 1.0) ||
          (qTokens.length <= 2 && matchedWeight >= 0.75);
      if (matchedWeight > 0 && qualifies) {
        final score = 320 + coverage * 520 + matchedWeight * 25;
        final field = inCodeOnly
            ? 'Item code'
            : inNameOnly
                ? 'Product name'
                : inAliasOnly
                    ? 'Alias'
                    : 'Keywords';
        consider(score, field);
      }
    }

    return best;
  }

  static bool _hasTokenMatch(String queryToken, List<String> tokens) {
    for (final token in tokens) {
      if (token == queryToken) return true;
      if (queryToken.length >= 2 && token.startsWith(queryToken)) return true;
      if (queryToken.length >= 4 && token.contains(queryToken)) return true;
      if (queryToken.length >= 4 &&
          token.length >= 4 &&
          _similarity(queryToken, token) >= 0.72) {
        return true;
      }
    }
    return false;
  }

  static double _tokenWeight(String queryToken, List<String> tokens) {
    var best = 0.0;
    for (final token in tokens) {
      var weight = 0.0;
      if (token == queryToken) {
        weight = 1;
      } else if (queryToken.length >= 2 && token.startsWith(queryToken)) {
        weight = 0.92;
      } else if (queryToken.length >= 4 && token.contains(queryToken)) {
        weight = 0.8;
      } else if (queryToken.length >= 4 && token.length >= 4) {
        final similarity = _similarity(queryToken, token);
        if (similarity >= 0.72) weight = 0.65 * similarity;
      }
      if (weight > best) best = weight;
    }
    return best;
  }

  static double _similarity(String a, String b) {
    if (a == b) return 1;
    if (a.isEmpty || b.isEmpty) return 0;
    final x = a.length > 64 ? a.substring(0, 64) : a;
    final y = b.length > 64 ? b.substring(0, 64) : b;
    final distance = _levenshtein(x, y);
    final longest = x.length > y.length ? x.length : y.length;
    return 1 - distance / longest;
  }

  static int _levenshtein(String a, String b) {
    var previous = List<int>.generate(b.length + 1, (i) => i);
    var current = List<int>.filled(b.length + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      current[0] = i;
      final ca = a.codeUnitAt(i - 1);
      for (var j = 1; j <= b.length; j++) {
        final cost = ca == b.codeUnitAt(j - 1) ? 0 : 1;
        final deletion = previous[j] + 1;
        final insertion = current[j - 1] + 1;
        final substitution = previous[j - 1] + cost;
        var value = deletion < insertion ? deletion : insertion;
        if (substitution < value) value = substitution;
        current[j] = value;
      }
      final swap = previous;
      previous = current;
      current = swap;
    }
    return previous[b.length];
  }
}
