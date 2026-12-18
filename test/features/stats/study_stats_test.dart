import 'package:flutter_test/flutter_test.dart';

import 'domain_cases.dart' show cases;

void main() => cases.forEach((name, run) => test(name, run));
