import 'knowledge.dart';
import 'learning.dart';
import 'dart:async';
import 'brain.dart';
import 'package:flutter/material.dart';
import '../../../core/models/frog_presence.dart';
import '../../../state/app_controller.dart';
import '../../local_reader/reader_store.dart';

Future<void> showFrogConversation(BuildContext c, AppController ctrl) {
  final owner = readerOwnerForSession(ctrl.session);
  if (owner == null ||
      ctrl.isAppLocked ||
      ctrl.settings.frogPresence != FrogPresence.companion)
    return Future.value();
  return showModalBottomSheet<void>(
      context: c,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _Dialogue(ctrl: ctrl, owner: owner));
}

class _Dialogue extends StatefulWidget {
  const _Dialogue({required this.ctrl, required this.owner});
  final AppController ctrl;
  final String owner;
  @override
  State<_Dialogue> createState() => _DialogueState();
}

class _DialogueState extends State<_Dialogue> with WidgetsBindingObserver {
  final input = TextEditingController();
  final turns = <(bool, String)>[];
  bool active = true, thinking = false;
  int ticket = 0;
  FrogEmotion emotion = FrogEmotion.calm;
  FrogIntentAction action = FrogIntentAction.rest;
  bool generated = false;
  bool get authorized =>
      active &&
      mounted &&
      !widget.ctrl.isAppLocked &&
      widget.ctrl.signOut == SignOutState.idle &&
      widget.ctrl.settings.frogPresence == FrogPresence.companion &&
      readerOwnerForSession(widget.ctrl.session) == widget.owner;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.ctrl.addListener(_check);
  }

  void _check() {
    if (!authorized) {
      ticket++;
      thinking = false;
      generated = false;
      input.clear();
      turns.clear();
      unawaited(FrogBrain.stop());
      if (mounted) setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    active = s == AppLifecycleState.resumed;
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.ctrl.removeListener(_check);
    ticket++;
    unawaited(FrogBrain.stop());
    input.dispose();
    turns.clear();
    super.dispose();
  }

  Future<void> send(String raw) async {
    if (!authorized || thinking) return;
    final q = String.fromCharCodes(raw.trim().runes.take(350));
    if (q.isEmpty) return;
    final token = ++ticket;
    setState(() {
      if (turns.length >= 20) turns.removeRange(0, 2);
      turns.add((true, q));
      input.clear();
      thinking = true;
    });
    bool current() => authorized && token == ticket;
    try {
      final reply = await const FrogBrain().answer(q, widget.owner, current);
      if (current() && reply != null)
        setState(() {
          turns.add((false, reply.intent.line));
          emotion = reply.intent.emotion;
          action = reply.intent.action;
          generated = reply.generated;
        });
    } finally {
      if (current()) setState(() => thinking = false);
    }
  }

  String get avatar => switch ((emotion, action)) {
        (_, FrogIntentAction.hop) => 'jump/03',
        (FrogEmotion.joyful, _) => 'happy/01',
        (_, FrogIntentAction.look) => 'idle/01',
        (_, FrogIntentAction.rest) => 'rest/03',
        _ => 'idle/01'
      };
  @override
  Widget build(BuildContext context) {
    if (!authorized)
      return const SafeArea(child: ListTile(title: Text('Диалог закрыт')));
    return SafeArea(
        child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: SizedBox(
                height: 340,
                child: Column(children: [
                  ListTile(
                      leading: Image.asset(
                          'assets/frog_life/' + avatar + '.png',
                          height: 44,
                          width: 44),
                      title: const Text('Поговорить с лягушкой'),
                      subtitle: Text(thinking
                          ? 'Думаю на этом устройстве…'
                          : generated
                              ? 'Экспериментальная модель · может ошибаться'
                              : 'Локальная подборка · переписка не сохраняется')),
                  Expanded(
                      child: ListView(reverse: true, children: [
                    for (final v in turns.reversed)
                      ListTile(
                          dense: true,
                          leading: Icon(v.$1
                              ? Icons.person_outline
                              : Icons.pets_outlined),
                          title: Text(v.$2))
                  ])),
                  if (turns.isEmpty)
                    TextButton.icon(
                        icon: const Icon(Icons.explore_outlined),
                        label: const Text('Материалы и олимпиады'),
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    FrogLearningPage(ctrl: widget.ctrl)))),
                  if (turns.isEmpty)
                    Wrap(spacing: 6, children: [
                      for (final q in ['Дроби', 'Идея проекта', 'Книги'])
                        ActionChip(label: Text(q), onPressed: () => send(q))
                    ]),
                  Padding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 8, 8),
                      child: Row(children: [
                        Expanded(
                            child: TextField(
                                controller: input,
                                maxLength: 350,
                                buildCounter: (context,
                                        {required currentLength,
                                        required isFocused,
                                        maxLength}) =>
                                    null,
                                decoration: const InputDecoration(
                                    hintText: 'Что разберём?'),
                                onSubmitted: send)),
                        IconButton(
                            tooltip: 'Отправить',
                            icon: const Icon(Icons.send_outlined),
                            onPressed: thinking ? null : () => send(input.text))
                      ]))
                ]))));
  }
}
