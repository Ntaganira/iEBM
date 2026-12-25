import 'package:shared_preferences/shared_preferences.dart';

import 'app_data_repository.dart';
import 'app_data_repository_prefs.dart';

AppDataRepository createAppDataRepository(SharedPreferences prefs) =>
    PrefsAppDataRepository(prefs);
