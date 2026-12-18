import 'question_round.dart';

const performanceThresholds = (attention: .40, strong: .70);

enum Performance { review, attention, strong }

extension SubjectPerformance on SubjectScore {
  double get accuracy => correct / total;

  Performance get performance {
    if (accuracy >= performanceThresholds.strong) return Performance.strong;
    if (accuracy >= performanceThresholds.attention) {
      return Performance.attention;
    }
    return Performance.review;
  }
}
