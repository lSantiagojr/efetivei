import 'dart:convert';

import '../../planner/domain/study_activity.dart';
import '../../planner/domain/study_calendar.dart';

List<int> studySessions(int minutes) => [
  for (var left = minutes; left > 0; left -= 50) left > 50 ? 50 : left,
];

List<int> trailSessions(StudyCalendarBlock block) =>
    block.minutes > 50 &&
        (block.activity == StudyActivity.questions ||
            block.activity == StudyActivity.review)
    ? studySessions(block.minutes)
    : const [];

String trailBlockKey(String goal, StudyCalendarBlock block) => jsonEncode([
  goal,
  block.date.toIso8601String(),
  block.startMinute,
  block.minutes,
  block.activity.name,
  block.subjectKey,
  block.contentId,
  block.topic,
]);
