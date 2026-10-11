import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CampusIdApp());
}

const navy = Color(0xFF14243C);
const navyLight = Color(0xFF223E66);
const blue = Color(0xFF3569F6);
const page = Color(0xFFF4F6FA);
const muted = Color(0xFF68758A);

class CampusIdApp extends StatelessWidget {
  const CampusIdApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Campus ID',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: page,
        colorScheme: ColorScheme.fromSeed(seedColor: blue),
        appBarTheme: const AppBarTheme(
          backgroundColor: page,
          foregroundColor: navy,
          elevation: 0,
          centerTitle: false,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
          labelStyle: const TextStyle(color: muted),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Color(0xFFE1E7F0)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Color(0xFFE1E7F0)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: blue, width: 1.5),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Colors.redAccent),
          ),
        ),
      ),
      home: const CreateIdScreen(),
    );
  }
}

// ─────────────────────────── Data ───────────────────────────

class StudentData {
  final String name;
  final String roll;
  final String college;
  final String department;
  final String course;
  final String year;
  final String photoPath;

  const StudentData({
    required this.name,
    required this.roll,
    required this.college,
    required this.department,
    required this.course,
    required this.year,
    required this.photoPath,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'roll': roll,
        'college': college,
        'department': department,
        'course': course,
        'year': year,
        'photoPath': photoPath,
      };

  factory StudentData.fromJson(Map<String, dynamic> json) => StudentData(
        name: json['name'] as String? ?? '',
        roll: json['roll'] as String? ?? '',
        college: json['college'] as String? ?? '',
        department: json['department'] as String? ?? '',
        course: json['course'] as String? ?? '',
        year: json['year'] as String? ?? '',
        photoPath: json['photoPath'] as String? ?? '',
      );
}

String createStudentId(StudentData data) {
  final normalizedRoll =
      data.roll.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  return 'DEMO-${normalizedRoll.isEmpty ? 'STUDENT' : normalizedRoll}';
}

Map<String, dynamic> studentQrPayload(StudentData data) => {
      'app': 'CAMPUS_ID_DEMO',
      'version': 1,
      'studentId': createStudentId(data),
      'name': data.name,
      'rollNumber': data.roll,
      'college': data.college,
      'department': data.department,
      'course': data.course,
      'academicYear': data.year,
      'verificationStatus': 'NOT_VERIFIED',
    };

String studentQrJson(StudentData data) => jsonEncode(studentQrPayload(data));

String studentDetailsText(Map<String, dynamic> payload) {
  String value(String key) {
    final result = payload[key]?.toString().trim() ?? '';
    return result.isEmpty ? 'Not provided' : result;
  }

  return '''CAMPUS ID — DEMO STUDENT DETAILS

Name: ${value('name')}
Roll Number: ${value('rollNumber')}
College: ${value('college')}
Department: ${value('department')}
Course: ${value('course')}
Academic Year: ${value('academicYear')}
Demo ID: ${value('studentId')}
Verification: NOT VERIFIED

This is a demo record, not proof of identity or enrollment.''';
}

// ─────────────────────────── Create screen ───────────────────────────

class CreateIdScreen extends StatefulWidget {
  const CreateIdScreen({super.key});

  @override
  State<CreateIdScreen> createState() => _CreateIdScreenState();
}

class _CreateIdScreenState extends State<CreateIdScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _roll = TextEditingController();
  final _college = TextEditingController();
  final _department = TextEditingController();
  final _course = TextEditingController();
  final _year = TextEditingController();
  final _picker = ImagePicker();

  String _photoPath = '';
  bool _loading = true;
  bool _opening = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadDraft();
  }

  @override
  void dispose() {
    _name.dispose();
    _roll.dispose();
    _college.dispose();
    _department.dispose();
    _course.dispose();
    _year.dispose();
    super.dispose();
  }

  Future<void> _loadDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      _name.text = prefs.getString('student_name') ?? '';
      _roll.text = prefs.getString('student_roll') ?? '';
      _college.text = prefs.getString('student_college') ?? '';
      _department.text = prefs.getString('student_department') ?? '';
      _course.text = prefs.getString('student_course') ?? '';
      _year.text = prefs.getString('student_year') ?? '';
      _photoPath = prefs.getString('student_photo_path') ?? '';
    } catch (_) {
      // A failed draft read should not prevent the app from opening.
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveDraft({bool showMessage = false}) async {
    setState(() => _saving = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('student_name', _name.text.trim());
      await prefs.setString('student_roll', _roll.text.trim());
      await prefs.setString('student_college', _college.text.trim());
      await prefs.setString('student_department', _department.text.trim());
      await prefs.setString('student_course', _course.text.trim());
      await prefs.setString('student_year', _year.text.trim());
      await prefs.setString('student_photo_path', _photoPath);
      if (showMessage && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Draft saved on this device.')),
        );
      }
    } catch (_) {
      if (showMessage && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the draft.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 88,
        maxWidth: 1400,
      );
      if (picked == null || !mounted) return;

      final appDir = await getApplicationDocumentsDirectory();
      final photoDir = Directory('${appDir.path}/campus_id_photos');
      if (!await photoDir.exists()) {
        await photoDir.create(recursive: true);
      }

      final extension = picked.path.contains('.')
          ? picked.path.substring(picked.path.lastIndexOf('.'))
          : '.jpg';
      final safeName =
          'student_photo_${DateTime.now().millisecondsSinceEpoch}$extension';
      final saved = await File(picked.path).copy('${photoDir.path}/$safeName');

      if (!mounted) return;
      setState(() => _photoPath = saved.path);
      await _saveDraft();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to select or save that photo.')),
      );
    }
  }

  Future<void> _showPhotoOptions() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickPhoto(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take a photo'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickPhoto(ImageSource.camera);
              },
            ),
            if (_photoPath.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('Remove photo'),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  setState(() => _photoPath = '');
                  await _saveDraft();
                },
              ),
          ],
        ),
      ),
    );
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) return 'Please enter this field';
    return null;
  }

  String? _rollValidator(String? value) {
    final basic = _required(value);
    if (basic != null) return basic;
    if (value!.trim().length < 3) return 'Enter a valid roll number';
    return null;
  }

  Future<void> _generate() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate() || _opening) return;

    final data = StudentData(
      name: _name.text.trim(),
      roll: _roll.text.trim(),
      college: _college.text.trim(),
      department: _department.text.trim(),
      course: _course.text.trim(),
      year: _year.text.trim(),
      photoPath: _photoPath,
    );

    setState(() => _opening = true);
    await _saveDraft();
    if (!mounted) return;

    try {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => IdPreviewScreen(data: data)),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _clearDraft() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear saved details?'),
        content: const Text(
          'This removes the saved student details from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final prefs = await SharedPreferences.getInstance();
    for (final key in [
      'student_name',
      'student_roll',
      'student_college',
      'student_department',
      'student_course',
      'student_year',
      'student_photo_path',
    ]) {
      await prefs.remove(key);
    }

    if (_photoPath.isNotEmpty) {
      try {
        final file = File(_photoPath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }

    if (!mounted) return;

    _name.clear();
    _roll.clear();
    _college.clear();
    _department.clear();
    _course.clear();
    _year.clear();
    setState(() => _photoPath = '');

    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved details cleared.')));
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photoPath.isNotEmpty && File(_photoPath).existsSync()
        ? File(_photoPath)
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const BrandTitle(),
        actions: [
          IconButton(
            tooltip: 'Scan QR code',
            icon: const Icon(Icons.qr_code_scanner_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ScanQrScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Clear saved details',
            onPressed: _loading ? null : _clearDraft,
            icon: const Icon(Icons.restart_alt_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        gradient: const LinearGradient(
                          colors: [navy, navyLight],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.badge_rounded,
                              color: Colors.white, size: 34),
                          SizedBox(height: 18),
                          Text(
                            'Your campus.\nYour identity.',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 29,
                              height: 1.08,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                            ),
                          ),
                          SizedBox(height: 10),
                          Text(
                            'Create a digital ID preview in minutes.',
                            style: TextStyle(
                              color: Color(0xFFD7E4FF),
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Student details',
                            style: TextStyle(
                              color: navy,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _saveDraft(showMessage: true),
                          icon: const Icon(Icons.save_outlined, size: 18),
                          label: Text(_saving ? 'Saving...' : 'Save draft'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Your draft stays on this device. No account required.',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: InkWell(
                        onTap: _showPhotoOptions,
                        borderRadius: BorderRadius.circular(24),
                        child: Column(
                          children: [
                            Container(
                              width: 108,
                              height: 108,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE7EDFF),
                                borderRadius: BorderRadius.circular(25),
                                border: Border.all(
                                  color: const Color(0xFFD5DFFF),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: photo == null
                                  ? const Icon(
                                      Icons.add_a_photo_outlined,
                                      color: blue,
                                      size: 35,
                                    )
                                  : Image.file(photo, fit: BoxFit.cover),
                            ),
                            const SizedBox(height: 9),
                            Text(
                              photo == null
                                  ? 'Add student photo'
                                  : 'Change student photo',
                              style: const TextStyle(
                                color: blue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            const Text(
                              'Optional · JPG or PNG',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 25),
                    _sectionHeader('PERSONAL INFORMATION'),
                    const SizedBox(height: 12),
                    _input(
                      _name,
                      'Full name',
                      'e.g. Eswara Sai Marre',
                      Icons.person_outline,
                      validator: _required,
                      capitalization: TextCapitalization.words,
                    ),
                    _input(
                      _roll,
                      'Roll number',
                      'e.g. 24CSE001',
                      Icons.badge_outlined,
                      validator: _rollValidator,
                      capitalization: TextCapitalization.characters,
                    ),
                    const SizedBox(height: 6),
                    _sectionHeader('ACADEMIC INFORMATION'),
                    const SizedBox(height: 12),
                    _input(
                      _college,
                      'College name',
                      'Enter your college name',
                      Icons.account_balance_outlined,
                      validator: _required,
                      capitalization: TextCapitalization.words,
                    ),
                    _input(
                      _department,
                      'Department',
                      'e.g. Computer Science Engineering',
                      Icons.school_outlined,
                      validator: _required,
                      capitalization: TextCapitalization.words,
                    ),
                    _input(
                      _course,
                      'Course / programme',
                      'e.g. B.Tech',
                      Icons.menu_book_outlined,
                      validator: _required,
                      capitalization: TextCapitalization.words,
                    ),
                    _input(
                      _year,
                      'Academic year',
                      'e.g. 2026–2027',
                      Icons.calendar_month_outlined,
                      validator: _required,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 56,
                      child: FilledButton.icon(
                        onPressed: _opening ? null : _generate,
                        icon: const Icon(Icons.auto_awesome_rounded),
                        label: Text(
                          _opening ? 'Preparing ID...' : 'Preview digital ID',
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: navy,
                          foregroundColor: Colors.white,
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const NoticeBanner(
                      text:
                          'Prototype only. Details are user-entered and are not verified by a college.',
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _input(
    TextEditingController controller,
    String label,
    String hint,
    IconData icon, {
    required String? Function(String?) validator,
    TextCapitalization capitalization = TextCapitalization.none,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controller,
        validator: validator,
        textCapitalization: capitalization,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon, color: muted),
        ),
      ),
    );
  }
}

// ─────────────────────────── Preview screen ───────────────────────────

class IdPreviewScreen extends StatefulWidget {
  final StudentData data;

  const IdPreviewScreen({super.key, required this.data});

  @override
  State<IdPreviewScreen> createState() => _IdPreviewScreenState();
}

class _IdPreviewScreenState extends State<IdPreviewScreen> {
  final _screenshot = ScreenshotController();
  bool _working = false;

  String get _qrData => studentQrJson(widget.data);

  Future<Uint8List?> _capture() async {
    try {
      return await _screenshot.capture(pixelRatio: 3);
    } catch (_) {
      _message('Could not capture the ID card. Please try again.');
      return null;
    }
  }

  Future<void> _saveImage() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final bytes = await _capture();
      if (bytes == null || !mounted) return;
      await Gal.putImageBytes(
        bytes,
        name: 'Campus_ID_${_safeName(widget.data.roll)}',
      );
      _message('ID image saved to your gallery.');
    } on GalException catch (e) {
      _message('Gallery save failed: ${e.type.name}. Check photo permissions.');
    } catch (_) {
      _message('Could not save the image. Check gallery permissions.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _shareImage() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final bytes = await _capture();
      if (bytes == null || !mounted) return;
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/Campus_ID_${_safeName(widget.data.roll)}.png',
      );
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: 'Campus ID prototype — not an official or verified ID.',
        ),
      );
    } catch (_) {
      _message('Could not share the ID image.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final doc = pw.Document();

      final photoFile = widget.data.photoPath.isNotEmpty
          ? File(widget.data.photoPath)
          : null;

      pw.MemoryImage? photoImage;
      if (photoFile != null && await photoFile.exists()) {
        photoImage = pw.MemoryImage(await photoFile.readAsBytes());
      }

      final qr = await QrPainter(
        data: _qrData,
        version: QrVersions.auto,
        gapless: true,
      ).toImageData(600);

      if (qr == null) throw Exception('QR generation failed');
      final qrImage = pw.MemoryImage(qr.buffer.asUint8List());

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(36),
          build: (context) => pw.Center(
            child: pw.Container(
              width: 340,
              padding: const pw.EdgeInsets.all(22),
              decoration: pw.BoxDecoration(
                color: PdfColors.white,
                border: pw.Border.all(color: PdfColors.blueGrey300),
                borderRadius: pw.BorderRadius.circular(18),
              ),
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.all(18),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#14243C'),
                      borderRadius: pw.BorderRadius.circular(12),
                    ),
                    child: pw.Column(
                      children: [
                        pw.Text(
                          widget.data.college.toUpperCase(),
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 14,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 7),
                        pw.Text(
                          'DIGITAL STUDENT IDENTITY',
                          style: const pw.TextStyle(
                            color: PdfColors.blue100,
                            fontSize: 8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 20),
                  if (photoImage != null)
                    pw.ClipRRect(
                      horizontalRadius: 12,
                      verticalRadius: 12,
                      child: pw.Image(
                        photoImage,
                        width: 90,
                        height: 90,
                        fit: pw.BoxFit.cover,
                      ),
                    )
                  else
                    pw.Container(
                      width: 90,
                      height: 90,
                      alignment: pw.Alignment.center,
                      color: PdfColors.blue50,
                      child: pw.Text(
                        'PHOTO',
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                    ),
                  pw.SizedBox(height: 12),
                  pw.Text(
                    widget.data.name,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    widget.data.roll,
                    style: pw.TextStyle(
                      color: PdfColor.fromHex('#3569F6'),
                      fontSize: 12,
                    ),
                  ),
                  pw.SizedBox(height: 16),
                  _pdfRow('DEPARTMENT', widget.data.department),
                  _pdfRow('COURSE', widget.data.course),
                  _pdfRow('ACADEMIC YEAR', widget.data.year),
                  pw.SizedBox(height: 18),
                  pw.Image(qrImage, width: 100, height: 100),
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'DEMO QR · NOT VERIFIED',
                    style: pw.TextStyle(
                      color: PdfColors.orange800,
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 14),
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.all(10),
                    color: PdfColors.blue50,
                    child: pw.Text(
                      'PROTOTYPE — NOT AN OFFICIAL COLLEGE ID',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await Printing.layoutPdf(
        onLayout: (_) async => doc.save(),
        name: 'Campus_ID_${_safeName(widget.data.roll)}.pdf',
      );
    } catch (_) {
      _message('Could not create the PDF. Please try again.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  pw.Widget _pdfRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 100,
            child: pw.Text(
              label,
              style: const pw.TextStyle(
                fontSize: 8,
                color: PdfColors.blueGrey700,
              ),
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              value,
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  String _safeName(String input) =>
      input.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final photo = data.photoPath.isNotEmpty && File(data.photoPath).existsSync()
        ? File(data.photoPath)
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'ID Preview',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Scan QR code',
            icon: const Icon(Icons.qr_code_scanner_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ScanQrScreen()),
            ),
          ),
          IconButton(
            tooltip: 'QR details and sharing',
            icon: const Icon(Icons.qr_code_2_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => QrDetailsScreen(data: data)),
            ),
          ),
          IconButton(
            tooltip: 'Edit details',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          children: [
            const Text(
              'Your digital ID',
              style: TextStyle(
                color: navy,
                fontSize: 27,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.7,
              ),
            ),
            const SizedBox(height: 7),
            const Text(
              'Preview, save, print or share your card.',
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 22),
            Screenshot(
              controller: _screenshot,
              child: DigitalIdCard(
                data: data,
                photo: photo,
                qrData: _qrData,
                onQrTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => QrDetailsScreen(data: data),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const NoticeBanner(
              text:
                  'This card uses manually entered details. The QR is a demo identifier, not proof of enrollment.',
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _ActionButton(
                    icon: Icons.download_rounded,
                    label: 'Save image',
                    onPressed: _working ? null : _saveImage,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ActionButton(
                    icon: Icons.picture_as_pdf_outlined,
                    label: 'Export PDF',
                    onPressed: _working ? null : _exportPdf,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                onPressed: _working ? null : _shareImage,
                icon: const Icon(Icons.share_outlined),
                label: const Text('Share ID image'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: navy,
                  side: const BorderSide(color: Color(0xFFD5DDE9)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
              ),
            ),
            if (_working) ...[
              const SizedBox(height: 18),
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              const Text(
                'Preparing your ID...',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted),
              ),
            ],
            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit student details'),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── ID card widget ───────────────────────────

class DigitalIdCard extends StatelessWidget {
  final StudentData data;
  final File? photo;
  final String qrData;
  final VoidCallback? onQrTap; // NEW: fixes the compile error

  const DigitalIdCard({
    super.key,
    required this.data,
    required this.photo,
    required this.qrData,
    this.onQrTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
            color: navy.withValues(alpha: 0.10),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [navy, navyLight, Color(0xFF315A96)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.24),
                    ),
                  ),
                  child: const Icon(
                    Icons.school_rounded,
                    color: Colors.white,
                    size: 29,
                  ),
                ),
                const SizedBox(height: 13),
                Text(
                  data.college.toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'DIGITAL STUDENT IDENTITY',
                  style: TextStyle(
                    color: Color(0xFFD6E4FF),
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 23, 22, 22),
            child: Column(
              children: [
                Container(
                  width: 106,
                  height: 106,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8EEFF),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: const Color(0xFFD9E2FF),
                      width: 2,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: photo == null
                      ? const Icon(Icons.person_rounded, size: 67, color: blue)
                      : Image.file(photo!, fit: BoxFit.cover),
                ),
                const SizedBox(height: 15),
                Text(
                  data.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: navy,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF0FF),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    data.roll.toUpperCase(),
                    style: const TextStyle(
                      color: blue,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Divider(color: Color(0xFFE7EBF2)),
                const SizedBox(height: 9),
                _cardDetail('DEPARTMENT', data.department),
                _cardDetail('COURSE', data.course),
                _cardDetail('ACADEMIC YEAR', data.year),
                const SizedBox(height: 19),
                GestureDetector(
                  onTap: onQrTap,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(color: const Color(0xFFE6EAF1)),
                    ),
                    child: QrImageView(
                      data: qrData,
                      version: QrVersions.auto,
                      size: 142,
                      backgroundColor: Colors.white,
                      errorCorrectionLevel: QrErrorCorrectLevel.M,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'DEMO QR · NOT VERIFIED',
                  style: TextStyle(
                    color: Color(0xFF9A5B00),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            color: const Color(0xFFEAF0FF),
            child: const Text(
              'PROTOTYPE — NOT AN OFFICIAL COLLEGE ID',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: navy,
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.55,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cardDetail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: const TextStyle(
                color: muted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: navy,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── QR details screen ───────────────────────────

class QrDetailsScreen extends StatefulWidget {
  final StudentData data;
  const QrDetailsScreen({super.key, required this.data});

  @override
  State<QrDetailsScreen> createState() => _QrDetailsScreenState();
}

class _QrDetailsScreenState extends State<QrDetailsScreen> {
  bool _working = false;

  Future<void> _shareQr() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final bytes = await QrPainter(
        data: studentQrJson(widget.data),
        version: QrVersions.auto,
        gapless: false,
        errorCorrectionLevel: QrErrorCorrectLevel.Q,
      ).toImageData(1000, format: ImageByteFormat.png);
      if (bytes == null) throw Exception('QR rendering failed');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${createStudentId(widget.data)}_QR.png');
      await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text:
              'Campus ID QR — DEMO, NOT VERIFIED. Anyone who scans it can read the encoded student details.',
        ),
      );
    } catch (_) {
      _showMessage('Could not share the QR image. Please try again.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _shareDetails() async {
    final text = studentDetailsText(studentQrPayload(widget.data));
    await SharePlus.instance.share(ShareParams(text: text));
  }

  Future<void> _copyDetails() async {
    try {
      await Clipboard.setData(
        ClipboardData(text: studentDetailsText(studentQrPayload(widget.data))),
      );
      _showMessage('Student details copied to clipboard.');
    } catch (_) {
      _showMessage('Could not copy details. Please try again.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'QR Details',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Scan a QR code',
            icon: const Icon(Icons.qr_code_scanner_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ScanQrScreen()),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [navy, navyLight],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              children: [
                const Icon(Icons.qr_code_2_rounded,
                    color: Colors.white, size: 30),
                const SizedBox(height: 8),
                const Text(
                  'Your scannable student QR',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Tap share to send the QR or its readable details.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFD7E4FF)),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: QrImageView(
                    data: studentQrJson(data),
                    size: 230,
                    version: QrVersions.auto,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.Q,
                    gapless: false,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'DEMO — NOT VERIFIED',
                  style: TextStyle(
                    color: Color(0xFFFFD7A1),
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE1E7F0)),
            ),
            child: Column(
              children: [
                _detailRow('Demo ID', createStudentId(data)),
                _detailRow('Full name', data.name),
                _detailRow('Roll number', data.roll),
                _detailRow('College', data.college),
                _detailRow('Department', data.department),
                _detailRow('Course', data.course),
                _detailRow('Academic year', data.year),
                _detailRow('Verification', 'NOT VERIFIED'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const NoticeBanner(
            text:
                'Anyone who receives this QR can scan it and read the details encoded in it. This demo QR does not verify identity or enrollment.',
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: _working ? null : _shareQr,
              icon: const Icon(Icons.qr_code_2_rounded),
              label: const Text('Share QR Image'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: _working ? null : _shareDetails,
              icon: const Icon(Icons.share_outlined),
              label: const Text('Share Student Details'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: _working ? null : _copyDetails,
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy Details'),
            ),
          ),
          if (_working)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: LinearProgressIndicator(),
            ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ScanQrScreen()),
            ),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Scan a QR code'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 112,
              child: Text(
                label,
                style: const TextStyle(
                  color: muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              child: Text(
                value.trim().isEmpty ? 'Not provided' : value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  color: navy,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
}

// ─────────────────────────── Scanner ───────────────────────────

class ScanQrScreen extends StatefulWidget {
  const ScanQrScreen({super.key});

  @override
  State<ScanQrScreen> createState() => _ScanQrScreenState();
}

class _ScanQrScreenState extends State<ScanQrScreen> {
  bool _processing = false;
  String? _error;

  void _onDetect(BarcodeCapture capture) {
    if (_processing) return;
    final raw = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>()
        .firstWhere((value) => value.trim().isNotEmpty, orElse: () => '');
    if (raw.isEmpty) return;

    setState(() {
      _processing = true;
      _error = null;
    });

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('QR content must be a JSON object.');
      }
      if (decoded['app'] != 'CAMPUS_ID_DEMO') {
        throw const FormatException(
          'This QR code is not a Campus ID demo code.',
        );
      }
      if (decoded['version'] != 1) {
        throw const FormatException('This QR code version is not supported.');
      }
      if (decoded['verificationStatus'] != 'NOT_VERIFIED') {
        throw const FormatException('Unrecognized verification status.');
      }
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ScannedQrResultScreen(payload: decoded),
        ),
      ).then((_) {
        if (mounted) setState(() => _processing = false);
      });
    } catch (error) {
      setState(() {
        _processing = false;
        _error = error is FormatException
            ? error.message
            : 'This QR code is invalid or unsupported.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text(
            'Scan QR Code',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Text(
                  'Place a Campus ID QR code inside the frame.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted),
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        MobileScanner(onDetect: _onDetect),
                        IgnorePointer(
                          child: Center(
                            child: Container(
                              width: 250,
                              height: 250,
                              decoration: BoxDecoration(
                                border: Border.all(color: blue, width: 4),
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                          ),
                        ),
                        if (_processing)
                          const Center(child: CircularProgressIndicator()),
                      ],
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF0F0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 14),
                const NoticeBanner(
                  text:
                      'Only QR codes with the Campus ID demo format are displayed. A valid QR is not proof of identity or enrollment.',
                ),
              ],
            ),
          ),
        ),
      );
}

class ScannedQrResultScreen extends StatelessWidget {
  final Map<String, dynamic> payload;
  const ScannedQrResultScreen({super.key, required this.payload});

  @override
  Widget build(BuildContext context) {
    final details = studentDetailsText(payload);

    Widget row(String label, String key) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 112,
                child: Text(
                  label,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  (payload[key]?.toString().trim().isNotEmpty ?? false)
                      ? payload[key].toString()
                      : 'Not provided',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                      color: navy, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Scanned Student Details')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [navy, navyLight]),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              children: [
                Icon(Icons.verified_user_outlined,
                    color: Colors.white, size: 34),
                SizedBox(height: 10),
                Text(
                  'DEMO — NOT VERIFIED',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'QR contents were read successfully. Enrollment has not been verified.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFD7E4FF)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE1E7F0)),
            ),
            child: Column(
              children: [
                row('Demo ID', 'studentId'),
                row('Full name', 'name'),
                row('Roll number', 'rollNumber'),
                row('College', 'college'),
                row('Department', 'department'),
                row('Course', 'course'),
                row('Academic year', 'academicYear'),
                row('Status', 'verificationStatus'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: () async {
                await SharePlus.instance.share(ShareParams(text: details));
              },
              icon: const Icon(Icons.share_outlined),
              label: const Text('Share Details'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: details));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Student details copied.')),
                  );
                }
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy Details'),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Shared widgets ───────────────────────────

class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Icon(Icons.school_rounded, color: blue, size: 29),
        SizedBox(width: 9),
        Text(
          'Campus ID',
          style: TextStyle(
            color: navy,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

class NoticeBanner extends StatelessWidget {
  final String text;

  const NoticeBanner({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6E5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFE2A8)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: Color(0xFF9A5B00),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Color(0xFF7B5100),
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: FilledButton.tonalIcon(
        onPressed: onPressed,
        icon: Icon(icon, size: 19),
        label: Text(label),
        style: FilledButton.styleFrom(
          foregroundColor: navy,
          backgroundColor: const Color(0xFFE7EDFF),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      ),
    );
  }
}

Widget _sectionHeader(String title) {
  return Text(
    title,
    style: const TextStyle(
      color: muted,
      fontSize: 11,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.15,
    ),
  );
}