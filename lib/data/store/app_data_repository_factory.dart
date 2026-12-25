import 'package:shared_preferences/shared_preferences.dart';

import 'app_data_repository.dart';
import 'app_data_repository_web.dart'
    if (dart.library.io) 'app_data_repository_io.dart' as platform;

AppDataRepository createAppDataRepository(SharedPreferences prefs) =>
    platform.createAppDataRepository(prefs);
