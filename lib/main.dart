import 'package:flutter/material.dart';

import 'app.dart';
import 'services/cloud.dart';
import 'services/location_sharing.dart';
import 'services/reminders.dart';
import 'theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Reminders.init();
  await Cloud.instance.init();
  await themeController.load();
  await LocationSharing.instance.attach();
  runApp(const OutlyApp());
}
