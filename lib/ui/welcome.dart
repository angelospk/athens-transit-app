// The first run: 3 crisp vector-first slides (live map & stops, routes & alerts,
// combined optional permissions for location and notifications). Only a new install
// sees it by itself; the menu's «Πώς δουλεύει» opens it again.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../background/service.dart';
import '../data/locate.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import 'theme.dart';
import 'widgets.dart' show Deps, SectionHeading;

const welcomeKey = 'welcome_v1';

/// true: the app shows the welcome instead of the map (a new install, or after «Διαγραφή όλων»).
final showWelcome = ValueNotifier<bool>(false);

/// A new install: no saved state from before the welcome existed, and the welcome not finished yet.
bool needsWelcome(SharedPreferences p) =>
    p.getBool(welcomeKey) != true && p.getString(stateKey) == null;

Future<void> markWelcomed(SharedPreferences p) => p.setBool(welcomeKey, true);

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
  bool _askingLoc = false, _askingNotes = false;

  static const _permPage = 2;
  static const _last = _permPage;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int i) => _pages.animateToPage(
    i,
    duration: const Duration(milliseconds: 280),
    curve: Curves.easeOutCubic,
  );

  Future<void> _requestLocation() async {
    if (_askingLoc) return;
    setState(() => _askingLoc = true);
    var ok = false;
    try {
      ok = await widget.askLocation();
    } finally {
      if (mounted) {
        setState(() {
          _loc = ok;
          _askingLoc = false;
        });
      }
    }
  }

  Future<void> _requestNotifications() async {
    if (_askingNotes) return;
    setState(() => _askingNotes = true);
    var ok = false;
    try {
      ok = await widget.askNotifications();
    } finally {
      if (mounted) {
        setState(() {
          _notes = ok;
          _askingNotes = false;
        });
      }
    }
  }

  void _onPrimary() {
    if (_at < _permPage) {
      _go(_at + 1);
      return;
    }
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final onPerm = _at == _permPage;
    return Scaffold(
      backgroundColor: t.ground,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  _language(context, l),
                  const Spacer(),
                  if (!onPerm)
                    TextButton(
                      onPressed: () => _go(_permPage),
                      child: Text(l.welcomeSkip),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _at = i),
                children: [
                  _FeatureSlide(
                    illustration: const _LiveMapIllustration(),
                    title: l.welcomeHomeTitle,
                    body: l.welcomeHomeBody,
                  ),
                  _FeatureSlide(
                    illustration: const _RoutesAlertsIllustration(),
                    title: l.welcomePlanTitle,
                    body: l.welcomePlanBody,
                  ),
                  _PermissionsSlide(
                    locAllowed: _loc,
                    notesAllowed: _notes,
                    askingLoc: _askingLoc,
                    askingNotes: _askingNotes,
                    onAskLocation: _requestLocation,
                    onAskNotifications: _requestNotifications,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Row(
                children: [
                  for (var i = 0; i <= _last; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _at ? 20 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == _at ? t.accent : t.grabber,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  const Spacer(),
                  if (onPerm) ...[
                    TextButton(
                      key: const ValueKey('skip-permissions'),
                      onPressed: (_askingLoc || _askingNotes)
                          ? null
                          : widget.onDone,
                      child: Text(l.welcomeNotNow),
                    ),
                    const SizedBox(width: 8),
                  ],
                  FilledButton(
                    key: ValueKey(onPerm ? 'welcome-start' : 'welcome-next'),
                    onPressed: (_askingLoc || _askingNotes) ? null : _onPrimary,
                    child: Text(onPerm ? l.welcomeStart : l.commonNext),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _language(BuildContext context, AppLocalizations l) {
    final now = Localizations.localeOf(context).languageCode;
    final store = Deps.maybeOf(context)?.store;
    return PopupMenuButton<String>(
      key: const ValueKey('welcomeLanguageBtn'),
      tooltip: 'Γλώσσα / Language',
      onSelected: (code) => store?.setLocaleCode(code),
      itemBuilder: (_) => [
        CheckedPopupMenuItem(
          value: 'el',
          checked: now == 'el',
          child: Text(l.languageGreek),
        ),
        CheckedPopupMenuItem(
          value: 'en',
          checked: now == 'en',
          child: Text(l.languageEnglish),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.language, size: 20),
            const SizedBox(width: 6),
            Text(
              l.welcomeLanguageLabel,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const Icon(Icons.arrow_drop_down, size: 18),
          ],
        ),
      ),
    );
  }
}

class _FeatureSlide extends StatelessWidget {
  const _FeatureSlide({
    required this.illustration,
    required this.title,
    required this.body,
  });

  final Widget illustration;
  final String title, body;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 320,
                  maxHeight: 280,
                ),
                child: illustration,
              ),
            ),
          ),
          const SizedBox(height: 24),
          SectionHeading(
            title,
            style: Ds.titleLg.copyWith(fontSize: 26, height: 1.18),
          ),
          const SizedBox(height: 10),
          Text(
            body,
            style: TextStyle(fontSize: 16, height: 1.45, color: t.muted),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _LiveMapIllustration extends StatelessWidget {
  const _LiveMapIllustration();

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: t.mapGround,
        borderRadius: BorderRadius.circular(Ds.rXl),
        border: Border.all(color: t.rule),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Stylized vector transit corridor with stop markers and live plate.
          Row(
            children: [
              _node(t, filled: false, icon: Icons.directions_bus_outlined),
              Expanded(child: Container(height: 4, color: t.accent)),
              _node(t, filled: true, icon: Icons.my_location),
              Expanded(child: Container(height: 4, color: t.outline)),
              _node(t, filled: false, icon: Icons.place_outlined),
            ],
          ),
          const SizedBox(height: 28),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: Ds.card(t),
            child: Row(
              children: [
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 30,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: t.accent,
                    borderRadius: BorderRadius.circular(Ds.rSm),
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      '040',
                      style: Ds.badge.copyWith(color: t.onAccent),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 10,
                        width: 112,
                        decoration: BoxDecoration(
                          color: t.ink.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(Ds.rXs),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 8,
                        width: 72,
                        decoration: BoxDecoration(
                          color: t.rule,
                          borderRadius: BorderRadius.circular(Ds.rXs),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: t.plate,
                    borderRadius: BorderRadius.circular(Ds.rXs),
                    border: Border.all(color: t.plateEdge),
                  ),
                  child: Text(
                    '3′',
                    style: TextStyle(
                      color: t.amber,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      height: 1.05,
                      fontFeatures: Ds.tabular,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _node(Tones t, {required bool filled, required IconData icon}) =>
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: filled ? t.accent : t.card,
          shape: BoxShape.circle,
          border: Border.all(color: filled ? t.accent : t.outline, width: 2),
        ),
        child: Icon(icon, size: 22, color: filled ? t.onAccent : t.ink),
      );
}

class _RoutesAlertsIllustration extends StatelessWidget {
  const _RoutesAlertsIllustration();

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(Ds.rXl),
        border: Border.all(color: t.rule),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: Ds.card(t),
            child: Row(
              children: [
                Icon(Icons.directions_walk, size: 22, color: t.muted),
                const SizedBox(width: 8),
                Icon(Icons.arrow_forward, size: 16, color: t.muted),
                const SizedBox(width: 8),
                Icon(Icons.directions_bus, size: 22, color: t.accent),
                const SizedBox(width: 8),
                Icon(Icons.arrow_forward, size: 16, color: t.muted),
                const SizedBox(width: 8),
                Icon(Icons.subway_outlined, size: 22, color: t.ink),
                const Spacer(),
                Text(
                  '18′',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: t.accent,
                    fontFeatures: Ds.tabular,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: Ds.card(t),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: t.accentSoft,
                    borderRadius: BorderRadius.circular(Ds.rMd),
                  ),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    size: 20,
                    color: t.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 10,
                        width: 120,
                        decoration: BoxDecoration(
                          color: t.ink.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(Ds.rXs),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 8,
                        width: 88,
                        decoration: BoxDecoration(
                          color: t.rule,
                          borderRadius: BorderRadius.circular(Ds.rXs),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.schedule, size: 18, color: t.onTime),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionsSlide extends StatelessWidget {
  const _PermissionsSlide({
    required this.locAllowed,
    required this.notesAllowed,
    required this.askingLoc,
    required this.askingNotes,
    required this.onAskLocation,
    required this.onAskNotifications,
  });

  final bool? locAllowed, notesAllowed;
  final bool askingLoc, askingNotes;
  final VoidCallback onAskLocation, onAskNotifications;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      children: [
        const SizedBox(height: 6),
        SectionHeading(
          l.welcomePermissionsHeader,
          style: Ds.titleLg.copyWith(fontSize: 24, height: 1.15),
        ),
        const SizedBox(height: 4),
        Text(
          l.welcomePermissionsSubtitle,
          style: TextStyle(fontSize: 14, height: 1.35, color: t.muted),
        ),
        const SizedBox(height: 12),
        _PermissionRow(
          buttonKey: const ValueKey('ask-location'),
          icon: Icons.my_location,
          title: l.welcomeLocationTitle,
          body: l.welcomeLocationBody,
          allowed: locAllowed,
          busy: askingLoc,
          onPressed: onAskLocation,
        ),
        const SizedBox(height: 10),
        _PermissionRow(
          buttonKey: const ValueKey('ask-notifications'),
          icon: Icons.notifications_outlined,
          title: l.welcomeNotificationsTitle,
          body: l.welcomeNotificationsBody,
          allowed: notesAllowed,
          busy: askingNotes,
          onPressed: onAskNotifications,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(Ds.rLg),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline, color: t.accent, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.welcomePrivacyTitle,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l.welcomePrivacyBody,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.3,
                        color: t.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          l.menuUnofficialNote,
          style: TextStyle(fontSize: 11.5, height: 1.35, color: t.muted),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.buttonKey,
    required this.icon,
    required this.title,
    required this.body,
    required this.allowed,
    required this.busy,
    required this.onPressed,
  });

  final Key buttonKey;
  final IconData icon;
  final String title, body;
  final bool? allowed;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: Ds.card(t),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: t.accentSoft,
                  borderRadius: BorderRadius.circular(Ds.rMd),
                ),
                child: Icon(icon, size: 18, color: t.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Ds.title.copyWith(fontSize: 15.5)),
                    const SizedBox(height: 2),
                    Text(
                      body,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.3,
                        color: t.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              if (allowed == true)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle, size: 17, color: t.onTime),
                    const SizedBox(width: 5),
                    Text(
                      l.welcomeGranted,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: t.onTime,
                      ),
                    ),
                  ],
                )
              else if (allowed == false)
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.info_outline, size: 17, color: t.late),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          l.welcomeDenied,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: t.late,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const Spacer(),
              if (allowed != true)
                OutlinedButton(
                  key: buttonKey,
                  onPressed: busy ? null : onPressed,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                  ),
                  child: Text(l.welcomeAllow),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
