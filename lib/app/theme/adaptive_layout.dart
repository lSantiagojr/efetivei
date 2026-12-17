import 'package:material_ui/material_ui.dart';

double textWidth(BuildContext context, String text, TextStyle? style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

Widget questionTitle(int current, int total) => LayoutBuilder(
  builder: (context, box) {
    final title = 'Questão $current de $total';
    final style = DefaultTextStyle.of(context).style
        .copyWith(decoration: TextDecoration.none);
    if (textWidth(context, title, style) <= box.maxWidth) {
      return Text(title, style: style);
    }
    final size = style.fontSize ?? 14;
    final enlarged = MediaQuery.textScalerOf(context).scale(size) > size;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: enlarged
          ? Text('$current/$total', semanticsLabel: title, style: style)
          : Text(title, style: style),
    );
  },
);

Widget actionPair(Widget first, Widget second, double gap) => LayoutBuilder(
  builder: (context, box) {
    final size = Theme.of(context).textTheme.labelLarge!.fontSize!;
    if ((box.maxWidth - gap) / 2 <
        MediaQuery.textScalerOf(context).scale(size) * 5) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          first,
          SizedBox(height: gap),
          second,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: first),
        SizedBox(width: gap),
        Expanded(child: second),
      ],
    );
  },
);
