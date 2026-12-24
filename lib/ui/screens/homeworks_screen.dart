import '../../features/frog_guide/target.dart';
import '../../features/frog_guide/companion/events.dart';
import '../../features/frog_guide/companion/lane.dart';
import 'package:flutter/material.dart';
import '../studio/studio_host.dart';
import '../studio/studio_block.dart';
import '../studio/studio_pick.dart';
import '../../features/homework_answer/answer_target.dart';
import '../../features/homework_answer/answer_button.dart';
import 'native_sections.dart';
import 'frame_rules_editor.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/clickable_homework_text.dart';
import '../widgets/lesson_attachment_row.dart';
import '../widgets/pinned_materials_widgets.dart';

class HomeworksScreen extends StatefulWidget {
  final AppController ctrl;

  const HomeworksScreen({super.key, required this.ctrl});

  @override
  State<HomeworksScreen> createState() => _HomeworksScreenState();
}

const _homeworkTabs=[HomeworkFilter.upcoming,HomeworkFilter.tomorrow,HomeworkFilter.withCdz];

class _HomeworksScreenState extends State<HomeworksScreen> {
  bool _historyBusy = false;
  bool _searchOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  ({String left, String right}) _dayBlockHeader(
    String iso,
    String todayIso,
    String tomorrowIso,
    String yesterdayIso,
  ) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return (left: iso.toUpperCase(), right: '');
    final dayMonth = MeshDateUtils.dayMonthGenitive(dt).toUpperCase();
    if (iso == todayIso) return (left: dayMonth, right: 'сегодня');
    if (iso == tomorrowIso) return (left: dayMonth, right: 'завтра');
    if (iso == yesterdayIso) return (left: dayMonth, right: 'вчера');
    return (left: dayMonth, right: MeshDateUtils.fullWeekday(dt).toLowerCase());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.ctrl, builder: (context, _) => _body(context));

  Widget _body(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    final s = ctrl.settings;
    final now = DateTime.now();
    final view = HomeworkView(now);
    final filter = s.homeworkFilter;
    final layout = s.homeworkFilterLayout;
    final items = view.select(ctrl.homeworks, layout, filter, query: _query);
    final yesterdayIso =
        MeshDateUtils.toIsoDate(DateTime(now.year, now.month, now.day - 1));
    final pending = ctrl.pendingHomeworksCount;
    String label(HomeworkFilter f) =>
        f == HomeworkFilter.upcoming && pending > 0
            ? '${f.label} ($pending)'
            : f.label;
    void select(HomeworkFilter f) =>
        ctrl.updateSettings(ctrl.settings.copyWith(homeworkFilter: f));
    final showProjectsCard =
        s.isMeshExtraEnabled(MeshExtraShortcut.homeworksProjects);

    final grouped = <String, List<HomeworkItem>>{};
    for (final hw in items) {
      final key = hw.dueDate.isNotEmpty ? hw.dueDate : 'Без даты';
      grouped.putIfAbsent(key, () => []).add(hw);
    }

    return Scaffold(
      appBar: AppBar(
        title: _searchOpen
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Поиск по предмету или тексту...',
                  border: InputBorder.none,
                  filled: false,
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v),
              )
            : ChromeTitle(ctrl, 'homeworks', 'Задания',
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w800)),
        actions: [
          if(!_searchOpen) FrogMomentLane(ctrl:ctrl,place:FrogPlace.homework,preferBody:true),
          IconButton(
            tooltip: _searchOpen ? 'Закрыть поиск' : 'Поиск',
            icon: Icon(
              _searchOpen ? Icons.close_rounded : Icons.search_rounded,
              size: 21,
            ),
            onPressed: () {
              setState(() {
                _searchOpen = !_searchOpen;
                if (!_searchOpen) {
                  _searchCtrl.clear();
                  _query = '';
                }
              });
            },
          ),
          if (layout == HomeworkFilterLayout.menu)
            FrogTarget('homework.filters', child: PopupMenuButton<HomeworkFilter>(
              tooltip: 'Фильтр заданий: ${filter.label}',
              icon: Icon(Icons.filter_list,
                  color: filter == HomeworkFilter.upcoming ? null : cs.primary),
              initialValue: filter,
              itemBuilder: (_) => [
                for (final f in HomeworkFilter.values)
                  CheckedPopupMenuItem(
                      value: f,
                      checked: filter == f,
                      child: StudioChromeText(
                          ctrl, 'hw', 'filter.${f.name}', label(f),
                          allLabel: 'Фильтры заданий'))
              ],
              onSelected: select,
            )),
          IconButton(
            tooltip: 'Обновить',
            icon: ctrl.isLoading
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: cs.primary,
                    ),
                  )
                : const Icon(Icons.refresh_rounded, size: 21),
            onPressed: ctrl.isLoading ? null : () => ctrl.refreshAll(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: StudioHost(ctrl:ctrl,area:'homeworks',local:[for(final dest in _homeworkTabs) StudioAction('filter.${dest.name}',dest.label,()=>ctrl.updateSettings(ctrl.settings.copyWith(homeworkFilter:dest,homeworkFilterLayout:layout==HomeworkFilterLayout.hidden?HomeworkFilterLayout.menu:layout)),priority:96)],onUnboundSwipe:layout==HomeworkFilterLayout.hidden?null:(side){final i=_homeworkTabs.indexOf(filter);select(_homeworkTabs[i<0?0:(i+(side==SwipeSide.left?1:-1)).clamp(0,_homeworkTabs.length-1)]);},child:Column(
        children: [
          if(!_searchOpen) const FrogCaption(place:FrogPlace.homework),
          if (layout == HomeworkFilterLayout.panel)
            SizedBox(width: double.infinity, child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
              child: Row(children: [for (final f in HomeworkFilter.values)
                Padding(padding: const EdgeInsets.only(right: 8), child: GestureDetector(
                  onLongPress: () => showChromeMenu(context, ctrl,
                      StudioChromeText.elementFor(
                          'hw', 'filter.${f.name}', label(f),
                          allLabel: 'Фильтры заданий')),
                  child: FrogTarget('homework.filters', child: ChoiceChip(
                    label: StudioChromeText(
                        ctrl, 'hw', 'filter.${f.name}', label(f),
                        allLabel: 'Фильтры заданий'),
                    selected: filter == f,
                    onSelected: (_) => select(f),
                  )),
                ))]),
            )),
          Expanded(
            child: AnimatedSwitcher(duration:const Duration(milliseconds:200),child:RefreshIndicator(key:ValueKey((filter,layout)),
              onRefresh: () => ctrl.refreshAll(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                children: [
                  if (showProjectsCard) ...[
                    _ProjectsBannerCard(ctrl: ctrl),
                    const SizedBox(height: 12)
                  ],
                  if (items.isEmpty)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 44),
                        child: Text(
                            _query.trim().isNotEmpty
                                ? 'По запросу ничего не найдено'
                                : layout == HomeworkFilterLayout.hidden
                                    ? 'Нет заданий на сегодня и следующие дни'
                                    : filter == HomeworkFilter.upcoming
                                        ? 'Нет невыполненных заданий на сегодня и следующие дни'
                                        : 'Нет заданий в этом разделе',
                            textAlign: TextAlign.center)),
                  for (final entry in grouped.entries) ...[
                    FrameCell(ctrl: ctrl, target: FrameTarget.homework, day: MeshDateUtils.strictIsoDay(entry.key), now: now,
                    builder: (frame) => _HomeworkDayBlock(
                      ctrl: ctrl,
                      header: _dayBlockHeader(
                          entry.key, view.today, view.tomorrow, yesterdayIso),
                      frame: frame,
                      items: entry.value,
                    )),
                    const SizedBox(height: 12),
                  ],
                  if (!ctrl.isDemo &&
                      layout != HomeworkFilterLayout.hidden &&
                      filter.includesHistory)
                    _olderButton(),
                  NativeWebFallbackFooter(
                      ctrl: ctrl,
                      url: 'https://school.mos.ru/diary/homeworks/homeworks'),
                ],
              ),
            )),
          ),
        ],
      )),
    );
  }

  Widget _olderButton() {
    final c = widget.ctrl;
    return TextButton.icon(
        icon: const Icon(Icons.history),
        label: Text(_historyBusy
            ? 'Загружаем…'
            : 'Раньше ${MeshDateUtils.formatRuDate(MeshDateUtils.toIsoDate(c.homeworkHistoryFrom))}'),
        onPressed: _historyBusy
            ? null
            : () async {
                setState(() => _historyBusy = true);
                try {
                  await c.loadEarlierHomework();
                } catch (_) {
                  if (mounted)
                    showAppSnackBar(context, const SnackBar(
                        content:
                            Text('Не удалось загрузить предыдущий месяц')));
                } finally {
                  if (mounted) setState(() => _historyBusy = false);
                }
              });
  }
}

class _ProjectsBannerCard extends StatelessWidget {
  final AppController ctrl;

  const _ProjectsBannerCard({required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: MeshTheme.blockShape(ctrl.settings),
      child: ListTile(
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.workspaces_outline, size: 19, color: cs.primary),
        ),
        title: const Text(
          'Проектные работы',
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          'Школьные индивидуальные и групповые проекты',
          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
        onTap: () =>
            openNativeSection(context, ctrl, SchoolTileId.projectWorks),
      ),
    );
  }
}

/// Grouped day block matching the clean MESH dark-card aesthetic:
/// header (`19 НОЯБРЯ` + `сегодня`/`завтра`), highlighted frame on today/tomorrow,
/// and neat per-subject sections separated by hairline dividers.
class _HomeworkDayBlock extends StatelessWidget {
  final AppController ctrl;
  final ({String left, String right}) header;
  final Color? frame;
  final List<HomeworkItem> items;

  const _HomeworkDayBlock({
    required this.ctrl,
    required this.header,
    required this.frame,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final s = ctrl.settings;
    final hPad = s.compactCards ? 13.0 : 16.0;
    final isFramed = frame != null;

    return StudioBlock(id:'day-${InteractionStyle.elementKey(items.first.dueDate)}',role:'day',family:'homeworks/day',day:items.first.dueDate,label:header.left,builder:(bg){final cs=StudioBlock.palette(context,bg);return Card(color:bg,
      clipBehavior: Clip.antiAlias,
      shape: MeshTheme.blockShape(s, frame: frame),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, 13, hPad, 10),
            child: Row(
              children: [
                StudioText('date',
                  header.left,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: isFramed ? cs.onSurface : cs.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                if (header.right.isNotEmpty)
                  StudioText('weekday',
                    header.right,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          isFramed ? FontWeight.w700 : FontWeight.w500,
                      color: isFramed ? cs.onSurface : cs.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: cs.outlineVariant),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: hPad,
                endIndent: hPad,
                color: cs.outlineVariant,
              ),
            _HomeworkSubjectSection(
              ctrl: ctrl,
              hw: items[i],
            ),
          ],
        ],
      ),
    );});
  }
}

class _HomeworkSubjectSection extends StatelessWidget {
  final AppController ctrl;
  final HomeworkItem hw;

  const _HomeworkSubjectSection({
    required this.ctrl,
    required this.hw,
  });

  void _shareHomework() {
    final due = hw.dueDate.isNotEmpty
        ? MeshDateUtils.formatDayMonthShort(hw.dueDate)
        : '';
    final buffer = StringBuffer()
      ..write(hw.subjectName)
      ..write(due.isNotEmpty ? ' (на $due):\n' : ':\n')
      ..write(
        hw.description.isNotEmpty ? hw.description : 'Задание в МЭШ',
      );
    Share.share(buffer.toString());
  }

  @override
  Widget build(BuildContext context) {
    final s = ctrl.settings;
    final pad = s.compactCards ? 12.0 : 15.0;
    final materials = hw.materials.where((m) =>
        m.isTest || s.materialMode != LessonMaterialMode.hidden).toList();
    final hasPinned = s.showPinnedFilesOnCard &&
        ctrl.pinnedMaterialsForSubject(hw.subjectName).isNotEmpty;

    return StudioBlock(id:'hw-${InteractionStyle.elementKey(hw.id)}',day:hw.dueDate,role:'homework',subject:hw.subjectName,label:hw.subjectName,builder:(bg){
      var materialIndex = 0;
      final cs=StudioBlock.palette(context,bg);return ColoredBox(color:bg??Colors.transparent,child:Padding(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(borderRadius:BorderRadius.circular(4),onTap:()async{
                      final owner=ctrl.dayOrderOwner;
                      await showDialog<void>(context:context,builder:(c)=>ListenableBuilder(listenable:ctrl,builder:(ctx,_){
                        if(ctrl.isAppLocked||ctrl.dayOrderOwner!=owner||ctrl.signOut!=SignOutState.idle)return const AlertDialog(content:Text('Задание недоступно'));
                        return AlertDialog(title:Text(hw.subjectName),content:SingleChildScrollView(child:Text(hw.description.isEmpty?'Для задания приложены материалы.':hw.description)),
                         actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Закрыть'))]);}));
                      if(context.mounted&&owner==ctrl.dayOrderOwner&&!ctrl.isAppLocked)FrogScope.react(context,FrogPlace.homework,FrogCue.homeworkOpened);
                    },child:StudioText('name',hw.subjectName,lesson:true,legacyPath:'homeworks/day-${InteractionStyle.elementKey(hw.dueDate)}/name-${InteractionStyle.elementKey(hw.id)}',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: hw.isDone ? cs.onSurfaceVariant : cs.onSurface,
                      ),
                    )),
                    if (s.showTeacher && hw.teacherName.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          MeshUpFilenameFormatter.formatTeacher(
                            hw.teacherName,
                            s.teacherFormat,
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (hw.description.isNotEmpty)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Поделиться заданием',
                  icon: Icon(
                    Icons.ios_share_rounded,
                    size: 17,
                    color: cs.onSurfaceVariant,
                  ),
                  onPressed: _shareHomework,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  final completing = !hw.isDone;
                  ctrl.toggleHomeworkDone(
                    homeworkEntryStudentId: hw.homeworkEntryStudentId,
                    targetDone: completing,
                    homeworkId: hw.id,
                  );
                  if (completing) FrogScope.react(
                    context, FrogPlace.homework, FrogCue.homeworkChecked);
                },
                child: Padding(
                  padding: const EdgeInsets.only(top: 1, right: 10, bottom: 4),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: hw.isDone ? cs.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: hw.isDone ? cs.primary : cs.onSurfaceVariant,
                        width: 1.7,
                      ),
                    ),
                    child: hw.isDone
                        ? Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: cs.onPrimary,
                          )
                        : null,
                  ),
                ),
              ),
              Expanded(
                child: hw.description.isNotEmpty
                    ? ClickableHomeworkText(
                        text: hw.description,
                        enableLinks: s.directHomeworkLinks,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.38,
                          decoration:
                              hw.isDone ? TextDecoration.lineThrough : null,
                          color: hw.isDone ? cs.onSurfaceVariant : cs.onSurface,
                        ),
                      )
                    : Text(
                        hw.materials.isNotEmpty
                            ? 'Цифровое домашнее задание (${hw.materials.length})'
                            : 'Прикреплённые материалы к уроку',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
              ),
            ],
          ),
          if (s.showCdzButtons && materials.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: materials.map((mat) {
                final tint = mat.isTest ? cs.primary : cs.secondary;
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => openCdzMaterial(
                    context,
                    ctrl,
                    material: mat,
                    homeworkEntryId: mat.homeworkEntryId ?? hw.homeworkEntryId,
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: tint.withValues(alpha: 0.34),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          mat.isTest
                              ? Icons.play_arrow_rounded
                              : Icons.menu_book_rounded,
                          size: 15,
                          color: tint,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: StudioText('cdz-${InteractionStyle.elementKey(mat.id+mat.uuid+mat.title)}',mat.isTest ? mat.title : s.materialMode.title(mat.title, materialIndex++),similar:mat.isTest?'action/cdz-test':'action/cdz-material',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: tint,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          AnswerButton(ctrl,AnswerTarget.forLesson('${hw.lessonId ?? ''}')),
          if (hw.attachments.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final att in hw.attachments)
              Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: LessonAttachmentRow(
                      key: ValueKey((hw.id, att.id, att.name, att.url)),
                      ctrl: ctrl,
                      attachment: att,
                      subject: hw.subjectName,
                      teacher: hw.teacherName,
                      dateIso: hw.dueDate)),
          ],
          if (hasPinned) ...[
            const SizedBox(height: 6),
            PinnedMaterialsDropdown(
              ctrl: ctrl,
              subject: hw.subjectName,
            ),
          ],
        ],
      ),
    ));});
  }
}
