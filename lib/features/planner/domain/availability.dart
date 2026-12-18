const highDailyAvailabilityMinutes = 10 * 60;
const maximumDailyAvailabilityMinutes = 24 * 60;
const defaultDailyStudyMinutes = [45, 45, 45, 45, 45, 0, 0];
const studyDurationOptions = [30, 45, 60, 90, 120, 150, 180, 240, 300, 360];

typedef SimpleAvailability = ({int minutes, Set<int> restDays});

SimpleAvailability? simpleAvailabilityFrom(List<int?> dailyMinutes) {
  final active = dailyMinutes.where((minutes) => minutes != 0).toSet();
  if (active.isEmpty) {
    return (minutes: 45, restDays: {0, 1, 2, 3, 4, 5, 6});
  }
  if (active.length != 1 || !studyDurationOptions.contains(active.single)) {
    return null;
  }
  return (
    minutes: active.single!,
    restDays: {
      for (final (day, minutes) in dailyMinutes.indexed)
        if (minutes == 0) day,
    },
  );
}

List<int> expandAvailability(SimpleAvailability availability) => [
  for (var day = 0; day < 7; day++)
    availability.restDays.contains(day) ? 0 : availability.minutes,
];

int? parseDailyAvailability(String text) {
  final minutes = int.tryParse(text.trim(), radix: 10);
  return minutes != null &&
          minutes >= 0 &&
          minutes <= maximumDailyAvailabilityMinutes
      ? minutes
      : null;
}
