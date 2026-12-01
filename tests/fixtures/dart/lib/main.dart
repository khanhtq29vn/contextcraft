import 'package:helper/helper.dart';
import 'dart:async';
export 'message.dart';
part 'part.dart';
/// Greets the caller.
class Greeting {
  String greet(String name) { return message(name); }
}
String run() => Greeting().greet('world');
