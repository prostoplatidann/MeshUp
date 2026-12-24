import 'package:flutter/material.dart';
import 'body.dart';
import 'events.dart';

class FrogInspector extends StatefulWidget {
  const FrogInspector({super.key});
  @override
  State<FrogInspector> createState() => _Inspector();
}

class _Inspector extends State<FrogInspector>
    with SingleTickerProviderStateMixin {
  late final c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500));
  FrogBodyState state = FrogBodyState.waiting;
  bool pixel = false, portal = false;
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Атлас движений')),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        const Text(
            'Ручной просмотр кадров и переходов. Дневник, оценки и расписание не меняются.'),
        AnimatedBuilder(
            animation: c,
            builder: (_, x) {
              if (state == FrogBodyState.hidden)
                return const SizedBox(height: 125);
              final a = FrogBodyArt.forState(state, c.value, FrogGesture.happy,
                  pixel: pixel, portal: portal);
              return SizedBox(
                  height: 125,
                  child: Image.asset(a.asset,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      excludeFromSemantics: true));
            }),
        SwitchListTile(
            title: const Text('Пиксельный облик'),
            value: pixel,
            onChanged: (v) => setState(() => pixel = v)),
        SwitchListTile(
            title: const Text('Сцена с порталом'),
            value: portal,
            onChanged: (v) => setState(() => portal = v)),
        Wrap(spacing: 4, children: [
          for (final s in FrogBodyState.values)
            ActionChip(
                label: Text(_names[s.index]),
                onPressed: () {
                  setState(() => state = s);
                  c.forward(from: 0);
                })
        ]),
      ]));
  static const _names = [
    'Появление',
    'Ожидание',
    'Наблюдение',
    'Подготовка',
    'Прыжок',
    'Приземление',
    'Теряет равновесие',
    'Падение',
    'Отдых',
    'Сон',
    'Чтение',
    'Наушники',
    'Общение',
    'Реакция',
    'Уход',
    'Возвращение',
    'Вне сцены'
  ];
}
