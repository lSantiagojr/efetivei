import '../../planner/domain/study_activity.dart';
import '../../planner/domain/study_calendar.dart';
import '../../questions/data/practice_store.dart';

String blockPracticeSubject(StudyCalendarBlock block) =>
    block.contentId ?? block.subjectKey.replaceFirst(RegExp('^catalog:'), '');

bool hasReviewMaterial(StudyCalendarBlock block, PracticeSnapshot? bank) {
  if (bank == null) return false;
  final subject = blockPracticeSubject(block);
  return bank.questions.any(
    (question) =>
        bank.missed(question.id) &&
        (block.subjectKey == wholeExamKey ||
            question.subjectKey == subject &&
                (block.topic == null || question.topic == block.topic)),
  );
}

typedef DayStudy = ({List<StudyCalendarBlock> blocks, bool missingReview});

DayStudy orderDayStudy(
  List<StudyCalendarBlock> blocks,
  PracticeSnapshot? bank, {
  bool requireReviewMaterial = true,
}) {
  final activities = <StudyCalendarBlock>[], reviews = <StudyCalendarBlock>[];
  var missingReview = false;
  for (final block in blocks) {
    if (block.activity != StudyActivity.review) {
      activities.add(block);
    } else if (!requireReviewMaterial ||
        block.state == CalendarBlockState.completed ||
        hasReviewMaterial(block, bank)) {
      reviews.add(block);
    } else {
      missingReview = bank != null;
    }
  }
  return (blocks: [...activities, ...reviews], missingReview: missingReview);
}
