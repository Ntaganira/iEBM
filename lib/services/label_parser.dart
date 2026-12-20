class ParsedLabel {
  const ParsedLabel({
    this.productName = '',
    this.partNumber = '',
    this.itemCode = '',
    this.barcode = '',
    this.weight = '',
    this.batchNo = '',
    this.expiryDate = '',
    this.alternateNames = const [],
    this.keywords = const [],
  });

  final String productName;
  final String partNumber;
  final String itemCode;
  final String barcode;
  final String weight;
  final String batchNo;
  final String expiryDate;
  final List<String> alternateNames;
  final List<String> keywords;

  bool get isEmpty =>
      productName.isEmpty &&
      partNumber.isEmpty &&
      itemCode.isEmpty &&
      barcode.isEmpty &&
      weight.isEmpty &&
      batchNo.isEmpty &&
      expiryDate.isEmpty &&
      alternateNames.isEmpty &&
      keywords.isEmpty;

  bool get isNotEmpty => !isEmpty;

  List<String> get searchQueries {
    final seen = <String>{};
    final queries = <String>[];
    for (final value in [
      barcode,
      itemCode,
      partNumber,
      productName,
      ...alternateNames,
      ...keywords.take(4),
    ]) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) continue;
      if (seen.add(trimmed.toLowerCase())) queries.add(trimmed);
    }
    return queries;
  }
}

class LabelParser {
  static final _namePattern = RegExp(
    r'^(?:product\s*name|item\s*name|description|desc|product|name)\s*[:\-]\s*(.+)$',
    caseSensitive: false,
  );
  static final _aliasPattern = RegExp(
    r'^(?:also\s+known\s+as|a\.?k\.?a\.?|alias(?:es)?|alternate\s+names?|alternative\s+names?|other\s+names?|local\s+name|translated\s+name)\s*[:\-]\s*(.+)$',
    caseSensitive: false,
  );
  static final _itemCodePattern = RegExp(
    r'(?:item\s*(?:code|no\.?|number|#)|product\s*code|item\s*id|code)\s*[:#\-]?\s*([A-Z0-9][A-Z0-9._/\-]{2,})',
    caseSensitive: false,
  );
  static final _partPattern = RegExp(
    r'(?:part\s*(?:no\.?|number|#)|p\s*/\s*n|sku|article\s*(?:no\.?|number)?)\s*[:#\-]?\s*([A-Z0-9][A-Z0-9._/\-]{1,})',
    caseSensitive: false,
  );
  static final _modelPattern = RegExp(
    r'model\s*(?:no\.?|number)?\s*[:#\-]?\s*([A-Z0-9][A-Z0-9._/\-]{1,})',
    caseSensitive: false,
  );
  static final _barcodeLabelPattern = RegExp(
    r'(?:barcode|bar\s*code|ean(?:-?13|-?8)?|upc(?:-?a)?|qr(?:\s*code)?|b\s*/\s*c)\s*[:#\-]?\s*([A-Za-z0-9][A-Za-z0-9\-\.]{5,})',
    caseSensitive: false,
  );
  static final _standaloneBarcodePattern = RegExp(r'(?<!\d)(\d{8,14})(?!\d)');
  static final _batchPattern = RegExp(
    r'(?:batch|lot)(?:\s*(?:no\.?|number|#))?\s*[:#\-]?\s*([A-Z0-9][A-Z0-9._/\-]{1,})',
    caseSensitive: false,
  );
  static final _expiryPattern = RegExp(
    r'^(?:exp(?:iry|iration|\.)?(?:\s*date)?|best\s*before|use\s*by|b\.?b\.?e?\.?)\s*[:#\-]?\s*(.+)$',
    caseSensitive: false,
  );
  static final _expiryInlinePattern = RegExp(
    r'(?:exp(?:iry|iration|\.)?(?:\s*date)?|best\s*before|use\s*by)\s*[:#\-]?\s*([0-9]{1,4}[\/\-\.][0-9]{1,2}[\/\-\.][0-9]{2,4}|[0-9]{1,2}[\/\-][0-9]{2,4}|[A-Za-z]{3,9}\s+[0-9]{1,2},?\s+[0-9]{2,4})',
    caseSensitive: false,
  );
  static final _weightPattern = RegExp(
    r'(?<![A-Za-z0-9])(\d+(?:[.,]\d+)?)\s*(kgs?|kilograms?|gms?|grams?|g|mg|lbs?|oz|ltrs?|litres?|liters?|lt|l|ml|cl)\b',
    caseSensitive: false,
  );
  static final _noisePattern = RegExp(
    r'^(?:tax\s*invoice|invoice|receipt|mfg\.?\s*(?:date)?|manufactur(?:ed|ing)?|price|total|qty|quantity|amount|vat|tin|tel|phone|www\.|https?:|made\s+in|country\s+of\s+origin|batch|lot|exp(?:iry|\.)?|best\s*before|barcode|bar\s*code|ean|upc|sku|part\s*no|item\s*code|code\s*[:#]|net\s*(?:wt|weight|content|vol)|also\s+known|alias|alternate\s+name|alternative\s+name|other\s+name|local\s+name|translated\s+name|a\.?k\.?a)',
    caseSensitive: false,
  );
  static final _wordPattern = RegExp(r"[A-Za-z][A-Za-z0-9'\-]*");
  static final _stopWords = <String>{
    'the',
    'and',
    'for',
    'with',
    'from',
    'this',
    'that',
    'product',
    'item',
    'name',
    'description',
    'code',
    'barcode',
    'batch',
    'expiry',
    'expiration',
    'date',
    'best',
    'before',
    'use',
    'net',
    'weight',
    'contents',
    'content',
    'made',
    'madein',
    'price',
    'total',
    'qty',
    'quantity',
    'tax',
    'invoice',
    'receipt',
    'www',
    'http',
    'https',
    'exp',
    'mfg',
    'ltd',
    'limited',
    'inc',
    'smart',
    'manufacturer',
    'model',
    'sku',
    'part',
    'lot',
    'g',
    'kg',
    'ml',
    'mg',
    'lb',
    'oz',
    'l',
  };

  static ParsedLabel parse(String rawText) {
    final text = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = text
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return const ParsedLabel();

    final fullText = lines.join('\n');
    String productName = '';
    String partNumber = '';
    String itemCode = '';
    String barcode = '';
    String weight = '';
    String batchNo = '';
    String expiryDate = '';
    final alternateNames = <String>[];

    for (final line in lines) {
      if (productName.isEmpty) {
        final match = _namePattern.firstMatch(line);
        if (match != null) {
          final parts = _splitNameList(match.group(1) ?? '');
          if (parts.isNotEmpty) {
            productName = parts.first;
            alternateNames.addAll(parts.skip(1));
          }
        }
      }
    }

    for (final line in lines) {
      final match = _aliasPattern.firstMatch(line);
      if (match != null) {
        alternateNames.addAll(_splitNameList(match.group(1) ?? ''));
      }
    }

    final itemMatch = _itemCodePattern.firstMatch(fullText);
    if (itemMatch != null) itemCode = _cleanToken(itemMatch.group(1) ?? '');
    final partMatch =
        _partPattern.firstMatch(fullText) ?? _modelPattern.firstMatch(fullText);
    if (partMatch != null) partNumber = _cleanToken(partMatch.group(1) ?? '');
    if (productName.isEmpty && partNumber.isEmpty && itemCode.isEmpty) {
      for (final line in lines) {
        final itemLine = _itemCodePattern.firstMatch(line);
        if (itemLine != null) itemCode = _cleanToken(itemLine.group(1) ?? '');
        final partLine =
            _partPattern.firstMatch(line) ?? _modelPattern.firstMatch(line);
        if (partLine != null) partNumber = _cleanToken(partLine.group(1) ?? '');
      }
    }

    final barcodeLabel = _barcodeLabelPattern.firstMatch(fullText);
    if (barcodeLabel != null) {
      barcode = _cleanToken(barcodeLabel.group(1) ?? '');
    }
    if (barcode.isEmpty) {
      for (final line in lines) {
        final match = _standaloneBarcodePattern.firstMatch(line);
        if (match != null) {
          barcode = match.group(1)!;
          break;
        }
      }
    }

    final batchMatch = _batchPattern.firstMatch(fullText);
    if (batchMatch != null) {
      batchNo = _cleanToken(batchMatch.group(1) ?? '');
    }

    for (final line in lines) {
      final match = _expiryPattern.firstMatch(line);
      if (match != null) {
        expiryDate = _cleanExpiry(match.group(1) ?? '');
        if (expiryDate.isNotEmpty) break;
      }
    }
    if (expiryDate.isEmpty) {
      final match = _expiryInlinePattern.firstMatch(fullText);
      if (match != null) expiryDate = _cleanExpiry(match.group(1) ?? '');
    }

    final weightMatch = _weightPattern.firstMatch(fullText);
    if (weightMatch != null) {
      weight = _formatWeight(weightMatch.group(1)!, weightMatch.group(2)!);
    }

    if (productName.isEmpty) {
      productName = _guessProductName(
        lines,
        barcode: barcode,
        itemCode: itemCode,
        partNumber: partNumber,
        batchNo: batchNo,
        expiryDate: expiryDate,
        weight: weight,
      );
    }

    final nameParts = _splitNameList(productName);
    if (nameParts.length > 1) {
      productName = nameParts.first;
      alternateNames.addAll(nameParts.skip(1));
    }

    final finalName = _titleCaseIfNeeded(productName);
    final cleanAlternates = <String>[];
    final seenAlternates = <String>{finalName.trim().toLowerCase()};
    for (final raw in alternateNames) {
      final value = _titleCaseIfNeeded(_cleanToken(raw));
      if (value.isEmpty) continue;
      if (seenAlternates.add(value.toLowerCase())) cleanAlternates.add(value);
    }

    final keywords = _extractKeywords(
      lines,
      excluded: [
        finalName,
        ...cleanAlternates,
        itemCode,
        partNumber,
        barcode,
        batchNo,
        expiryDate,
        weight,
      ],
    );

    return ParsedLabel(
      productName: finalName,
      partNumber: partNumber,
      itemCode: itemCode,
      barcode: barcode,
      weight: weight,
      batchNo: batchNo,
      expiryDate: expiryDate,
      alternateNames: cleanAlternates,
      keywords: keywords,
    );
  }

  static List<String> _splitNameList(String raw) {
    final cleaned = _cleanToken(raw);
    if (cleaned.isEmpty) return const [];
    return cleaned
        .split(RegExp(r'(?:,|;|\|)|\s+/\s+'))
        .map(_cleanToken)
        .where((value) => value.isNotEmpty)
        .toList();
  }

  static String _guessProductName(
    List<String> lines, {
    required String barcode,
    required String itemCode,
    required String partNumber,
    required String batchNo,
    required String expiryDate,
    required String weight,
  }) {
    final excluded = <String>{
      barcode,
      itemCode,
      partNumber,
      batchNo,
      expiryDate,
      weight,
    }.where((value) => value.isNotEmpty).toSet();
    String best = '';
    var bestScore = 0.0;
    for (var index = 0; index < lines.length && index < 8; index++) {
      final line = lines[index];
      if (_noisePattern.hasMatch(line)) continue;
      if (excluded.any((value) => line.contains(value))) continue;
      if (_standaloneBarcodePattern.hasMatch(line)) continue;
      if (_expiryInlinePattern.hasMatch(line)) continue;
      if (_batchPattern.hasMatch(line)) continue;
      if (_weightPattern.hasMatch(line) &&
          line.replaceAll(_weightPattern, '').trim().length < 3) {
        continue;
      }
      if (line.contains(RegExp(r'^[0-9\s\-./,:]+$'))) continue;
      final letters = RegExp(r'[A-Za-z]').allMatches(line).length;
      if (letters < 3) continue;
      final words = line.split(' ').length;
      final length = line.length;
      var score = letters.toDouble();
      if (length >= 4 && length <= 60) score += 8;
      if (words >= 2 && words <= 8) score += 6;
      if (line.endsWith(':') || line.endsWith('.')) score -= 3;
      if (line.contains('@') || line.contains(RegExp(r'\d{5,}'))) score -= 12;
      if (line == line.toUpperCase() && length >= 4) score += 3;
      score -= index * 1.5;
      if (score > bestScore) {
        bestScore = score;
        best = line;
      }
    }
    return _cleanToken(best);
  }

  static List<String> _extractKeywords(
    List<String> lines, {
    required List<String> excluded,
  }) {
    final seen = <String>{};
    final keywords = <String>[];
    final excludedLower = excluded
        .map((value) => value.trim().toLowerCase())
        .where((value) => value.isNotEmpty)
        .toList();
    for (final line in lines) {
      if (_noisePattern.hasMatch(line) && !line.contains(' ')) continue;
      for (final match in _wordPattern.allMatches(line)) {
        final word = match.group(0)!.trim().toLowerCase();
        if (word.length < 4) continue;
        if (_stopWords.contains(word)) continue;
        if (word.contains(RegExp(r'^\d+$'))) continue;
        if (excludedLower.any((value) => value == word || value.contains(word))) {
          continue;
        }
        if (seen.add(word)) {
          keywords.add(word);
          if (keywords.length >= 12) return keywords;
        }
      }
    }
    return keywords;
  }

  static String _formatWeight(String number, String unit) {
    final normalizedNumber = number.replaceAll(',', '.');
    final lower = unit.toLowerCase();
    String normalizedUnit;
    if (lower == 'kg' || lower == 'kgs' || lower.startsWith('kilogram')) {
      normalizedUnit = 'kg';
    } else if (lower == 'g' || lower == 'gm' || lower == 'gms' || lower.startsWith('gram')) {
      normalizedUnit = 'g';
    } else if (lower == 'mg') {
      normalizedUnit = 'mg';
    } else if (lower == 'lb' || lower == 'lbs') {
      normalizedUnit = 'lb';
    } else if (lower == 'oz') {
      normalizedUnit = 'oz';
    } else if (lower == 'ml') {
      normalizedUnit = 'mL';
    } else if (lower == 'cl') {
      normalizedUnit = 'cL';
    } else if (lower == 'l' || lower == 'lt' || lower == 'ltr' || lower == 'ltrs' ||
        lower.startsWith('litre') || lower.startsWith('liter')) {
      normalizedUnit = 'L';
    } else {
      normalizedUnit = unit;
    }
    return '$normalizedNumber $normalizedUnit';
  }

  static String _cleanToken(String value) => value
      .trim()
      .replaceAll(RegExp(r'^[:\-#\.\s]+'), '')
      .replaceAll(RegExp(r'[,;:\-#\s]+$'), '')
      .trim();

  static String _cleanExpiry(String value) {
    final cleaned = _cleanToken(value);
    if (cleaned.isEmpty) return '';
    final date = RegExp(
      r'([0-9]{1,4}[\/\-\.][0-9]{1,2}[\/\-\.][0-9]{2,4}|[0-9]{1,2}[\/\-][0-9]{2,4}|[A-Za-z]{3,9}\s+[0-9]{1,2},?\s+[0-9]{2,4})',
    ).firstMatch(cleaned);
    if (date != null) return _cleanToken(date.group(1)!);
    return cleaned.length > 24 ? cleaned.substring(0, 24).trim() : cleaned;
  }

  static String _titleCaseIfNeeded(String value) {
    if (value.isEmpty) return value;
    final letters = value.replaceAll(RegExp(r'[^A-Za-z]'), '');
    if (letters.length < 4) return value;
    final upper = letters.toUpperCase() == letters;
    final lower = letters.toLowerCase() == letters;
    if (!upper && !lower) return value;
    if (upper && value.length > 12) {
      return value
          .toLowerCase()
          .split(' ')
          .map((word) => word.isEmpty
              ? word
              : '${word[0].toUpperCase()}${word.substring(1)}')
          .join(' ');
    }
    return value;
  }
}
