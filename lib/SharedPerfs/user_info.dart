import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

class User {
  User(this.prefs);
  final SharedPreferences prefs;
  static User? instance;

  static Future<User> getInstance() async {
    if (instance != null) {
      return instance!;
    } else {
      final prefs = await SharedPreferences.getInstance();
      final user = User(prefs);
      User.instance = user;
      return user;
    }
  }

  set uid(String? uid) {
    if (uid == null) {
      prefs.remove('uid');
    } else {
      prefs.setString('uid', uid);
    }
  }

  String? get uid {
    return prefs.getString('uid');
  }

  set password(String? password) {
    if (password == null) {
      prefs.remove('password');
    } else {
      prefs.setString('password', password);
    }
  }

  String? get password {
    return prefs.getString('password');
  }

  // 判断是否已登录
  bool get isLogin =>
      uid != null &&
      uid!.isNotEmpty &&
      password != null &&
      password!.isNotEmpty;
  static const String _keyHolidayDefaults = 'holiday_defaults';

  /// 保存假期表单数据
  set holidayDefaults(Map<String, String> data) {
    prefs.setString(_keyHolidayDefaults, jsonEncode(data));
  }

  /// 获取假期表单数据
  Map<String, String> get holidayDefaults {
    final str = prefs.getString(_keyHolidayDefaults);
    if (str == null || str.isEmpty) return {};
    try {
      // 强转为 Map<String, String> 防止类型转换错误
      return Map<String, String>.from(jsonDecode(str));
    } catch (e) {
      return {};
    }
  }
}
