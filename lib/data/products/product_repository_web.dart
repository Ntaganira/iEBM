import 'package:shared_preferences/shared_preferences.dart';

import 'product_repository.dart';
import 'product_repository_prefs.dart';

ProductRepository createProductRepository(SharedPreferences prefs) =>
    PrefsProductRepository(prefs);
