import 'package:flutter/material.dart';

import '../../../../core/constants/app_modules.dart';

class AppNavigationController extends ChangeNotifier {
  AppModule _module = AppModule.dashboard;

  AppModule get module => _module;

  void goTo(AppModule module) {
    if (module == _module) return;
    _module = module;
    notifyListeners();
  }
}
