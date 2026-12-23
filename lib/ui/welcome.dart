// The first run: four short cards on what the app does, then dedicated steps for location and
// notifications that trigger the OS prompt directly on Next. Only a new install sees it by itself;
// the menu's «Πώς δουλεύει» opens it again.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../background/service.dart';
import '../data/locate.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import 'theme.dart';
import 'widgets.dart' show Deps;

const welcomeKey = 'welcome_v1';

/// true: the app shows the welcome instead of the map (a new install, or after «Διαγραφή όλων»).
final showWelcome = ValueNotifier<bool>(false);

/// A new install: no saved state from before the welcome existed, and the welcome not finished yet.
bool needsWelcome(SharedPreferences p) => p.getBool(welcomeKey) != true && p.getString(stateKey) == null;

Future<void> markWelcomed(SharedPreferences p) => p.setBool(welcomeKey, true);

// A screenshot of the feature on each card (assets/welcome, from docs/store/screenshots/src), and the
// part of it to show: the map, or the sheet at the bottom.
List<(String, Alignment, String, String)> _cards(AppLocalizations l) => [
      ('home', Alignment.center, l.welcomeHomeTitle, l.welcomeHomeBody),
      ('stop', Alignment.bottomCenter, l.welcomeStopTitle, l.welcomeStopBody),
      ('alert', Alignment.bottomCenter, l.welcomeAlertTitle, l.welcomeAlertBody),
      ('plan', Alignment.topCenter, l.welcomePlanTitle, l.welcomePlanBody),
    ];

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.onDone,
    this.askLocation = askLocationPermission,
    this.askNotifications = AlertService.askNotifications,
  });

  final VoidCallback onDone;
  final Future<bool> Function() askLocation, askNotifications; // true: allowed

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _pages = PageController();
  int _at = 0;
  bool? _loc, _notes; // null: not asked yet
  bool _asking = false;

  static const _locPage = 4;
  static const _notesPage = 5;
  static const _last = _notesPage;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int i) => _pages.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);

  Future<void> _onPrimary() async {
    if (_asking) return;
    if (_at < _locPage) {
      _go(_at + 1);
      return;
    }
    if (_at == _locPage) {
      if (_loc != true) {
        setState(() => _asking = true);
        bool ok = false;
        try {
          ok = await widget.askLocation();
        } finally {
          if (mounted) {
            setState(() {
              _loc = ok;
              _asking = false;
            });
          }
        }
      }
      if (mounted) _go(_notesPage);
      return;
    }
    if (_notes != true) {
      setState(() => _asking = true);
      bool ok = false;
      try {
        ok = await widget.askNotifications();
      } finally {
        if (mounted) {
          setState(() {
            _notes = ok;
            _asking = false;
          });
        }
      }
    }
    if (mounted) widget.onDone();
  }

  void _onNotNow() {
    if (_asking) return;
    if (_at == _locPage) {
      _go(_notesPage);
    } else {
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final onLoc = _at == _locPage;
    final onNotes = _at == _notesPage;
    final primaryLabel = onNotes
        ? (_notes == true ? l.welcomeStart : l.welcomeAllow)
        : onLoc
            ? (_loc == true ? l.commonNext : l.welcomeAllow)
            : l.commonNext;
    final primaryKey = onLoc
        ? const ValueKey('ask-location')
        : onNotes
            ? const ValueKey('ask-notifications')
            : null;
    return Scaffold(
      backgroundColor: t.ground,
      body: SafeArea(
        child: Column(children: [
          SizedBox(
            height: 48,
            child: Row(children: [
              _language(context, l),
              const Spacer(),
              if (_at < _locPage) TextButton(onPressed: () => _go(_locPage), child: Text(l.welcomeSkip)),
            ]),
          ),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (i) => setState(() => _at = i),
              children: [
                for (final (shot, part, title, body) in _cards(l)) _Card(shot: shot, part: part, title: title, body: body),
                _PermissionStep(
                  icon: Icons.my_location,
                  title: l.welcomeLocationTitle,
                  body: l.welcomeLocationBody,
                  allowed: _loc,
                  noteTitle: l.welcomePrivacyTitle,
                  noteBody: l.welcomePrivacyBody,
                  noteIcon: Icons.lock_outline,
                ),
                _PermissionStep(
                  icon: Icons.notifications_outlined,
                  title: l.welcomeNotificationsTitle,
                  body: l.welcomeNotificationsBody,
                  allowed: _notes,
                  footnote: l.menuUnofficialNote,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: Row(children: [
              for (var i = 0; i <= _last; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(right: 6),
                  width: i == _at ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(color: i == _at ? t.accent : t.rule, borderRadius: BorderRadius.circular(3)),
                ),
              const Spacer(),
              if (onLoc || onNotes) ...[
                TextButton(
                  key: ValueKey(onLoc ? 'skip-location' : 'skip-notifications'),
                  onPressed: _asking ? null : _onNotNow,
                  child: Text(l.welcomeNotNow),
                ),
                const SizedBox(width: 8),
              ],
              FilledButton(
                key: primaryKey,
                onPressed: _asking ? null : _onPrimary,
                child: Text(primaryLabel),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  // The globe: Ελληνικά or English, each in its own language, the one shown checked. The whole app follows.
  Widget _language(BuildContext context, AppLocalizations l) {
    final now = Localizations.localeOf(context).languageCode;
    final store = Deps.maybeOf(context)?.store;
    return PopupMenuButton<String>(
      key: const ValueKey('welcomeLanguageBtn'),
      tooltip: 'Γλώσσα / Language',
      icon: const Icon(Icons.language),
      onSelected: (code) => store?.setLocaleCode(code),
      itemBuilder: (_) => [
        CheckedPopupMenuItem(value: 'el', checked: now == 'el', child: Text(l.languageGreek)),
        CheckedPopupMenuItem(value: 'en', checked: now == 'en', child: Text(l.languageEnglish)),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.shot, required this.part, required this.title, required this.body});
  final String shot, title, body;
  final Alignment part;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // A phone-shaped frame: as large as the screen allows above the text.
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: .62,
              child: Container(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: t.rule, width: 1.5)),
                clipBehavior: Clip.antiAlias,
                child: Image.asset('assets/welcome/$shot.webp', fit: BoxFit.cover, alignment: part),
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.2)),
        const SizedBox(height: 10),
        Text(body, style: TextStyle(fontSize: 16, height: 1.45, color: t.muted)),
        const SizedBox(height: 8),
      ]),
    );
  }
}

class _PermissionStep extends StatelessWidget {
  const _PermissionStep({
    required this.icon,
    required this.title,
    required this.body,
    required this.allowed,
    this.noteTitle,
    this.noteBody,
    this.noteIcon,
    this.footnote,
  });

  final IconData icon;
  final String title, body;
  final bool? allowed;
  final String? noteTitle, noteBody, footnote;
  final IconData? noteIcon;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      children: [
        const SizedBox(height: 40),
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: t.accentSoft,
              borderRadius: BorderRadius.circular(Ds.rLg),
            ),
            child: Icon(icon, size: 30, color: t.accent),
          ),
        ),
        const SizedBox(height: 24),
        Text(title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, height: 1.2)),
        const SizedBox(height: 10),
        Text(body, style: TextStyle(fontSize: 16, height: 1.45, color: t.muted)),
        if (allowed == true) ...[
          const SizedBox(height: 16),
          Row(children: [
            Icon(Icons.check_circle, size: 18, color: t.onTime),
            const SizedBox(width: 6),
            Text(l.welcomeGranted, style: TextStyle(fontWeight: FontWeight.w600, color: t.onTime)),
          ]),
        ],
        if (noteTitle != null && noteBody != null) ...[
          const SizedBox(height: 28),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(Ds.rLg)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(noteIcon ?? Icons.lock_outline, color: t.accent, size: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(noteTitle!, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(noteBody!, style: TextStyle(fontSize: 13.5, height: 1.35, color: t.muted)),
                ]),
              ),
            ]),
          ),
        ],
        if (footnote != null) ...[
          const SizedBox(height: 28),
          Text(footnote!, style: TextStyle(fontSize: 12.5, height: 1.4, color: t.muted)),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}
