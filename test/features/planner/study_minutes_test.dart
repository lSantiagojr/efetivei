import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('o mesmo bloco de uma hora muda com o nível e o foco', () {
    StudyMinutes hour(
      SubjectLevel level, [
      StudyFocus focus = StudyFocus.adaptive,
    ]) => allocateStudy(
      minutes: 60,
      level: level,
      strategy: StudyStrategy(focus: focus),
      hasQuestions: true,
      hasReview: true,
    );
    expect(hour(SubjectLevel.never), (theory: 36, questions: 15, review: 9));
    expect(hour(SubjectLevel.hard), (theory: 27, questions: 21, review: 12));
    expect(hour(SubjectLevel.medium), (theory: 18, questions: 30, review: 12));
    expect(hour(SubjectLevel.easy), (theory: 6, questions: 39, review: 15));
    expect(hour(SubjectLevel.medium, StudyFocus.questions), (
      theory: 6,
      questions: 42,
      review: 12,
    ));
    expect(hour(SubjectLevel.medium, StudyFocus.finalReview), (
      theory: 0,
      questions: 30,
      review: 30,
    ));
  });

  test('arredondamentos respeitam o orçamento e o acervo de 0 a 1440 minutos', () {
    for (final focus in StudyFocus.values) {
      final strategy = StudyStrategy(focus: focus);
      for (final level in SubjectLevel.values) {
        for (final questions in [false, true]) {
          for (final review in [false, true]) {
            for (var minutes = 0; minutes <= 1440; minutes++) {
              final result = allocateStudy(
                minutes: minutes,
                level: level,
                strategy: strategy,
                hasQuestions: questions,
                hasReview: review,
              );
              if (result.theory + result.questions + result.review != minutes ||
                  result.theory < 0 ||
                  result.questions < 0 ||
                  result.review < 0 ||
                  !questions && result.questions != 0 ||
                  !review && result.review != 0 ||
                  focus == StudyFocus.finalReview &&
                      (questions || review) &&
                      result.theory != 0) {
                fail(
                  '$focus $level $minutes questões=$questions revisão=$review → $result',
                );
              }
            }
          }
        }
      }
    }
  });
}
