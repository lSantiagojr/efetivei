import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/press_feedback.dart';
import '../../friends/ui/widgets/social_controls.dart' as social;
export '../../friends/ui/widgets/social_controls.dart' hide button;

Widget button(String label, VoidCallback? action, {bool primary = false}) =>
    PressFeedback(
      onPressed: action,
      builder: (press) => social.button(label, press, primary: primary),
    );
