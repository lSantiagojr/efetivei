import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

enum SketchBrush { pen, highlighter, eraser, move }

@immutable
class SketchStroke {
  SketchStroke(this.brush, this.tone, this.width, List<Offset> points)
    : points = List.unmodifiable(points);

  final SketchBrush brush;
  final int tone;
  final double width;
  final List<Offset> points;
}

class QuestionToolsController extends ChangeNotifier {
  final _notes = <int, String>{};
  final _paper = <int, SketchPaper>{};
  final _paperListeners = <int, VoidCallback>{};
  PdfDocumentRefDirect? _pdf;
  String? _pdfTitle;
  int pdfPage = 1;
  int _request = 0;
  bool _disposed = false;

  String noteAt(int position) => _notes[position] ?? '';

  void setNote(int position, String value) {
    if (noteAt(position) == value) return;
    if (value.isEmpty) {
      _notes.remove(position);
    } else {
      _notes[position] = value;
    }
    notifyListeners();
  }

  bool hasNotes(int position) => noteAt(position).trim().isNotEmpty;

  bool hasAnnotation(int position) =>
      hasNotes(position) || (_paper[position]?.strokes.isNotEmpty ?? false);

  SketchPaper paperAt(int position) => _paper.putIfAbsent(position, () {
    final paper = SketchPaper();
    var annotated = false;
    void onPaperChanged() {
      final next = paper.strokes.isNotEmpty;
      if (next == annotated) return;
      annotated = next;
      notifyListeners();
    }

    _paperListeners[position] = onPaperChanged;
    paper.addListener(onPaperChanged);
    return paper;
  });

  PdfDocumentRefDirect? get pdf => _pdf;
  String? get pdfTitle => _pdfTitle;

  Future<bool> openPdf(String title, Uint8List bytes) async {
    final request = ++_request;
    await pdfrxFlutterInitialize();
    final document = await PdfDocument.openData(
      bytes,
      useProgressiveLoading: false,
    );
    if (_disposed || request != _request || document.pages.isEmpty) {
      await document.dispose();
      return false;
    }
    _releasePdf();
    _pdf = PdfDocumentRefDirect(document, autoDispose: false);
    _pdfTitle = title;
    pdfPage = 1;
    notifyListeners();
    return true;
  }

  void _releasePdf() {
    final document = _pdf?.document;
    _pdf = null;
    _pdfTitle = null;
    pdfPage = 1;
    if (document != null) {
      // O leitor termina de se desvincular na mesma atualização da árvore.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(document.dispose());
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  void discardAll() {
    _request++;
    _notes.clear();
    for (final paper in _paper.values) {
      paper.reset();
    }
    _releasePdf();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    _releasePdf();
    for (final entry in _paper.entries) {
      entry.value.removeListener(_paperListeners[entry.key]!);
      entry.value.dispose();
    }
    _paper.clear();
    _paperListeners.clear();
    super.dispose();
  }
}

class SketchPaper extends ChangeNotifier {
  final _history = <List<SketchStroke>>[const []];
  int _index = 0;
  double _zoom = 1;
  Offset _offset = Offset.zero;

  List<SketchStroke> get strokes => _history[_index];
  bool get canUndo => _index > 0;
  bool get canRedo => _index < _history.length - 1;
  double get zoom => _zoom;
  Offset get offset => _offset;

  void _record(List<SketchStroke> strokes) {
    _history.removeRange(_index + 1, _history.length);
    _history.add(List.unmodifiable(strokes));
    _index++;
    notifyListeners();
  }

  void addStroke(SketchStroke stroke) => _record([...strokes, stroke]);

  void clear() {
    if (strokes.isNotEmpty) _record([]);
  }

  void undo() {
    if (!canUndo) return;
    _index--;
    notifyListeners();
  }

  void redo() {
    if (!canRedo) return;
    _index++;
    notifyListeners();
  }

  Offset toPaper(Offset point) => (point - _offset) / _zoom;

  void move(Offset delta) {
    _offset += delta;
    notifyListeners();
  }

  void zoomBy(double factor, Offset anchor) {
    final next = (_zoom * factor).clamp(.5, 4.0);
    _offset = anchor - toPaper(anchor) * next;
    _zoom = next;
    notifyListeners();
  }

  void recenter() {
    _zoom = 1;
    _offset = Offset.zero;
    notifyListeners();
  }

  void reset() {
    _history
      ..clear()
      ..add(const []);
    _index = 0;
    recenter();
  }
}
