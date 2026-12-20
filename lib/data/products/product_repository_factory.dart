import 'package:shared_preferences/shared_preferences.dart';

import 'product_repository.dart';
import 'product_repository_web.dart'
    if (dart.library.io) 'product_repository_io.dart' as platform;

ProductRepository createProductRepository(SharedPreferences prefs) =>
    platform.createProductRepository(prefs);
