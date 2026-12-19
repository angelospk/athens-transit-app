// «Σχετικά» (menu.dart AboutScreen): the feedback form and «Τι νέο», as the web's ⓘ sheet
// (athens-transit-map FeedbackForm.svelte, AboutView.svelte).

import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/diag.dart';
import '../data/feedback.dart';
import '../data/releases.dart';
import '../l10n/l10n.dart';
import 'theme.dart';
import 'widgets.dart';

const followUrl = 'https://x.com/intent/follow?screen_name=twiceuponatimes';

/// The picked image's bytes, null when the user picked none.
typedef PickImage = Future<Uint8List?> Function();

/// The system photo picker (Android: no storage permission), the image cut to [maxSide] px.
Future<Uint8List?> pickScreenshot() async {
  final f = await ImagePicker().pickImage(
      source: ImageSource.gallery, maxWidth: maxSide.toDouble(), maxHeight: maxSide.toDouble(), imageQuality: imageQuality, requestFullMetadata: false);
  return f?.readAsBytes();
}

/// The device as the report shows it: the system and the screen in dp and in pixels.
String deviceLine(String os, String osVersion, Size dp, double ratio) =>
    'Στάσεις app · $os $osVersion · ${dp.width.round()}×${dp.height.round()} dp · '
    '${(dp.width * ratio).round()}×${(dp.height * ratio).round()} px';

void _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

enum _Status { edit, sending, failed, done }

/// «Γνώμη ή πρόβλημα;»: text and an optional screenshot. A failed send keeps both; a sent one says thanks.
class FeedbackForm extends StatefulWidget {
  const FeedbackForm({super.key, required this.version, this.pickImage = pickScreenshot});
  final String version; // «0.3.0 (9)»
  final PickImage pickImage;

  @override
  State<FeedbackForm> createState() => _FeedbackFormState();
}

class _FeedbackFormState extends State<FeedbackForm> {
  final _text = TextEditingController();
  FeedbackImage? _image;
  String? _imageErr, _sendErr;
  var _status = _Status.edit;
  var _picking = false;

  bool get _busy => _status == _Status.sending;
  bool get _canSend => canSendFeedback(_text.text) && !_busy && !_picking;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Map<String, Object?> _payload({bool shown = false}) {
    final mq = MediaQuery.of(context);
    return feedbackPayload(
      text: _text.text,
      version: widget.version,
      page: 'app/${Deps.of(context).store.city.id}/about',
      ua: deviceLine(Platform.operatingSystem, Platform.operatingSystemVersion, mq.size, mq.devicePixelRatio),
      diag: diag.snapshot(),
      image: _image,
      shown: shown,
    );
  }

  Future<void> _pick() async {
    final l = context.l10n;
    setState(() {
      _picking = true;
      _imageErr = null;
    });
    FeedbackImage? img;
    String? err;
    try {
      final bytes = await widget.pickImage();
      if (bytes != null) {
        img = FeedbackImage.of(bytes);
        if (img == null) {
          err = l.aboutFeedbackImageError;
        } else if (!img.fits) {
          img = null;
          err = l.aboutFeedbackImageTooBig;
        }
      }
    } catch (_) {
      err = l.aboutFeedbackImageError;
    }
    if (!mounted) return;
    setState(() {
      _picking = false;
      _image = img ?? _image;
      _imageErr = err;
    });
  }

  Future<void> _send() async {
    if (!_canSend) return;
    final api = Deps.of(context).api;
    final payload = _payload();
    setState(() {
      _status = _Status.sending;
      _sendErr = null;
    });
    final r = await api.sendReport(payload);
    if (!mounted) return;
    setState(() {
      if (r.ok) {
        _text.clear();
        _image = null;
        _imageErr = null;
        _status = _Status.done;
      } else {
        _status = _Status.failed;
        _sendErr = r.error;
      }
    });
    if (r.ok) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 250), alignment: 0.1);
      });
    }
  }

  String _failure(AppLocalizations l) => switch (_sendErr) {
        'busy' => l.aboutFeedbackBusy,
        'bad_image' || 'too_big' => l.aboutFeedbackBadImage,
        _ => l.aboutFeedbackFailed,
      };

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    if (_status == _Status.done) {
      return Column(children: [
        Icon(Icons.check_circle_outline, size: 40, color: t.onTime),
        const SizedBox(height: 8),
        Text(l.aboutFeedbackThanks, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700), textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(l.aboutFeedbackFollowAsk, style: TextStyle(color: t.muted), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(onPressed: () => _open(followUrl), icon: const Icon(Icons.open_in_new, size: 18), label: Text(l.aboutFeedbackFollow)),
        ),
        TextButton(onPressed: () => setState(() => _status = _Status.edit), child: Text(l.aboutFeedbackAgain)),
      ]);
    }
    final err = TextStyle(fontSize: 12.5, color: t.problemFg);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(l.aboutFeedbackTitle, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      const SizedBox(height: 2),
      Text(l.aboutFeedbackBody, style: TextStyle(color: t.muted)),
      const SizedBox(height: 10),
      TextField(
        key: const ValueKey('feedback-text'),
        controller: _text,
        readOnly: _busy,
        minLines: 4,
        maxLines: 8,
        maxLength: maxText,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: l.aboutFeedbackHint, labelText: l.aboutFeedbackLabel, alignLabelWithHint: true, counterText: '', border: const OutlineInputBorder()),
      ),
      const SizedBox(height: 4),
      Row(children: [
        Expanded(child: _status == _Status.failed ? Text(_failure(l), style: err) : const SizedBox()),
        Text('${_text.text.length}/$maxText', style: TextStyle(fontSize: 12, color: t.muted, fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
      const SizedBox(height: 8),
      if (_image case final img?)
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(border: Border.all(color: t.rule), borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.memory(img.bytes, width: 44, height: 44, fit: BoxFit.cover, cacheWidth: 132,
                  errorBuilder: (_, _, _) => const SizedBox(width: 44, height: 44, child: Icon(Icons.image_outlined))),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(l.aboutFeedbackImage, style: TextStyle(color: t.muted))),
            IconButton(onPressed: _busy ? null : () => setState(() => _image = null), tooltip: l.aboutFeedbackImageRemove, icon: const Icon(Icons.close)),
          ]),
        )
      else
        OutlinedButton.icon(
          onPressed: _busy || _picking ? null : _pick,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(l.aboutFeedbackAttach),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
        ),
      if (_imageErr != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_imageErr!, style: err)),
      const SizedBox(height: 10),
      FilledButton(
        onPressed: _canSend ? _send : null,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
        child: Text(_busy ? l.aboutFeedbackSending : l.aboutFeedbackSend),
      ),
      const SizedBox(height: 10),
      Text(l.aboutFeedbackPrivacy, style: TextStyle(fontSize: 11.5, color: t.muted), textAlign: TextAlign.center),
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: const ValueKey('feedback-shown'),
          title: Text(l.aboutFeedbackWhatIsSent, style: TextStyle(fontSize: 13.5, color: t.muted)),
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 4),
          children: [
            Container(
              constraints: const BoxConstraints(maxHeight: 240),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: t.ground, borderRadius: BorderRadius.circular(8)),
              child: SingleChildScrollView(
                child: SelectableText(const JsonEncoder.withIndent(' ').convert(_payload(shown: true)),
                    key: const ValueKey('feedback-json'), style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
              ),
            ),
          ],
        ),
      ),
    ]);
  }
}

const _months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/// The release notes that belong to the build currently in the stores. Keep these in the app so
/// the About page still explains the update when GitHub is unavailable or before its release is
/// published there.
class CurrentChangelog extends StatelessWidget {
  const CurrentChangelog({super.key, required this.version});
  final String version;

  static const _el = [
    'Πιο αξιόπιστες live αφίξεις, με σαφή ένδειξη όταν μια γραμμή είναι εκτός σύνδεσης ή έχει παλιά δεδομένα.',
    'Νέος σχεδιασμός διαδρομής και παρακολούθηση ολόκληρου του ταξιδιού, με επιβίβαση, αλλαγές, χαμένες συνδέσεις και επανυπολογισμό.',
    'Καλύτερα αγαπημένα για στάσεις και γραμμές, με σωστή κατεύθυνση και πλατφόρμα, ακόμη και χωρίς σύνδεση.',
    'Αναζήτηση σε ελληνικά, greeklish και λατινικούς χαρακτήρες, με αναζήτηση κοντά σε σημείο ή περιοχή και επιβεβαίωση αβέβαιων διευθύνσεων.',
    'Ζωντανή απεικόνιση λεωφορείων και Προαστιακού, μαζί με σταθμούς μετρό και τραμ, εξόδους και χρήσιμους κωδικούς στάσεων.',
    'Επιλογή πόλης και υποστήριξη περισσότερων ελληνικών πόλεων, με τοπικά δεδομένα και σαφή ενημέρωση για ό,τι δεν είναι διαθέσιμο.',
    'Βελτιωμένες ειδοποιήσεις, υπενθυμίσεις και widgets, καθώς και feedback με προαιρετικό screenshot από τα «Σχετικά».',
  ];

  static const _en = [
    'More reliable live arrivals, with a clear state when a line is offline or its data is stale.',
    'A new trip planner and whole-trip follow mode, including boarding, transfers, missed connections and replanning.',
    'Better stop and line favourites, with the right direction and platform, including offline access.',
    'Search in Greek, Greeklish and Latin characters, plus search near a place or area and confirmation for uncertain addresses.',
    'Live buses and suburban rail, plus metro and tram stations, station exits and useful stop codes.',
    'City switching and support for more Greek cities, with local data and clear notes about anything unavailable.',
    'Improved alerts, reminders and widgets, plus optional screenshots in feedback from About.',
  ];

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final notes = Localizations.localeOf(context).languageCode == 'el' ? _el : _en;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(l.aboutCurrentChangelogTitle, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text(l.aboutCurrentChangelogVersion(version), style: TextStyle(color: context.tones.muted)),
      const SizedBox(height: 6),
      for (final note in notes)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('•  ', style: TextStyle(color: context.tones.muted)),
            Expanded(child: Text(note)),
          ]),
        ),
    ]);
  }
}

/// «Τι νέο»: the app's GitHub Releases, the newest open and the older ones folded.
class WhatsNew extends StatefulWidget {
  const WhatsNew({super.key, this.excludeVersion});
  final String? excludeVersion;
  @override
  State<WhatsNew> createState() => _WhatsNewState();
}

class _WhatsNewState extends State<WhatsNew> {
  Future<List<Release>>? _releases;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _releases ??= Deps.of(context).api.releases();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final muted = TextStyle(color: t.muted);
    Widget link(String label, String url) => Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: () => _open(url), style: TextButton.styleFrom(padding: EdgeInsets.zero), child: Text(label)),
        );
    return FutureBuilder<List<Release>>(
      future: _releases,
      builder: (context, snap) {
        final rs = snap.data?.where((r) => widget.excludeVersion == null || r.tag != 'v${widget.excludeVersion}').toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l.aboutWhatsNew, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          if (snap.hasError)
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
              Text(l.aboutWhatsNewFailed, style: muted),
              link(l.aboutWhatsNewOnGitHub, releasesPage),
            ])
          else if (rs == null)
            Text(l.aboutWhatsNewLoading, style: muted)
          else if (rs.isEmpty)
            Text(l.aboutWhatsNewEmpty, style: muted)
          else ...[
            for (final (i, r) in rs.indexed)
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: ValueKey('release-${r.tag}'),
                  initiallyExpanded: i == 0,
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  title: Text(r.title.contains(r.tag) ? r.title : '${r.tag} · ${r.title}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(l.aboutDate(r.date.toLocal().day, l.statsMonthName(_months[r.date.toLocal().month - 1])), style: muted),
                  children: [
                    for (final n in r.notes)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('•  ', style: muted),
                          Expanded(child: Text(n)),
                        ]),
                      ),
                  ],
                ),
              ),
            link(l.aboutWhatsNewAll, releasesPage),
          ],
        ]);
      },
    );
  }
}
