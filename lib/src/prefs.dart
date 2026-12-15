import 'package:shared_preferences/shared_preferences.dart';

const defaultMaxChars = 20000;

/// How many characters the text viewer shows before cutting a long file.
Future<int> loadMaxChars() async {
  try {
    return (await SharedPreferences.getInstance()).getInt('maxChars') ?? defaultMaxChars;
  } catch (_) {
    return defaultMaxChars; // storage unavailable (e.g. in tests): the default is fine
  }
}

Future<void> saveMaxChars(int n) async {
  try {
    await (await SharedPreferences.getInstance()).setInt('maxChars', n);
  } catch (_) {}
}
