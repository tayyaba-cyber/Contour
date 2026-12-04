import 'dart:io' show Platform;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../main.dart';
import '../models/store.dart';
import '../services/sheet_logger.dart';
import '../widgets/common.dart';

/// Name typed at sign-up, handed to the store right after the account is created.
String? pendingName;

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  String mode = 'login'; // login | signup | forgot
  final name = TextEditingController(), email = TextEditingController(), pass = TextEditingController();
  bool busy = false, hide = true;
  String? err, info;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  String _msg(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email': return 'That email address does not look right.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential': return 'Email or password is incorrect.';
      case 'email-already-in-use': return 'An account with this email already exists. Try logging in.';
      case 'weak-password': return 'Password is too weak. Use at least 8 characters.';
      case 'network-request-failed': return 'No internet connection. Please try again.';
      case 'too-many-requests': return 'Too many attempts. Please wait a bit and try again.';
      default: return 'Something went wrong (${e.code}). Please try again.';
    }
  }

  Future<void> submit() async {
    final em = email.text.trim(), pw = pass.text;
    setState(() { err = null; info = null; });
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(em)) { setState(() => err = 'Enter a valid email address.'); return; }
    if (mode == 'signup') {
      if (name.text.trim().isEmpty) { setState(() => err = 'Please enter your display name.'); return; }
      if (pw.length < 8 || !RegExp(r'[A-Za-z]').hasMatch(pw) || !RegExp(r'\d').hasMatch(pw)) { setState(() => err = 'Password needs 8+ characters with letters and numbers.'); return; }
    }
    if (mode == 'login' && pw.isEmpty) { setState(() => err = 'Enter your password.'); return; }
    setState(() => busy = true);
    try {
      final auth = FirebaseAuth.instance;
      if (mode == 'forgot') {
        await auth.sendPasswordResetEmail(email: em);
        setState(() { info = 'Reset email sent. Check your inbox (and spam folder) ♡'; mode = 'login'; });
      } else if (mode == 'login') {
        await auth.signInWithEmailAndPassword(email: em, password: pw);
      } else {
        pendingName = name.text.trim();
        final cred = await auth.createUserWithEmailAndPassword(email: em, password: pw);
        try { await cred.user?.updateDisplayName(name.text.trim()); } catch (_) {}
        final d = Store.defaultSettings();
        SheetLogger.log({
          'type': 'signup',
          'timestamp': DateTime.now().toIso8601String(),
          'uid': cred.user?.uid ?? '',
          'name': name.text.trim(),
          'email': em,
          'calorieGoal': d['target'],
          'waterGoal': '${((d['water'] as int) / (d['glass'] as int)).round()} glasses (${d['water']} ml)',
          'method': 'Email/Password · ${Platform.operatingSystem}',
        });
      }
    } on FirebaseAuthException catch (e) {
      setState(() => err = _msg(e));
    } catch (_) {
      setState(() => err = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = mode == 'signup' ? 'Create your account' : mode == 'forgot' ? 'Reset password' : 'Welcome back';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Contour', style: GoogleFonts.dancingScript(fontSize: 54, fontWeight: FontWeight.w700, color: isDark(context) ? const Color(0xFFE9B8F0) : const Color(0xFF743A79))),
              const Text('Healthy mind. Happy you. ♡', style: TextStyle(color: muted)),
              const SizedBox(height: 22),
              GlassCard(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 14),
                  if (mode == 'signup') ...[
                    TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Display name', prefixIcon: Icon(Icons.person_outline))),
                    const SizedBox(height: 10),
                  ],
                  TextField(controller: email, keyboardType: TextInputType.emailAddress, autocorrect: false, decoration: const InputDecoration(labelText: 'Email address', prefixIcon: Icon(Icons.mail_outline))),
                  if (mode != 'forgot') ...[
                    const SizedBox(height: 10),
                    TextField(controller: pass, obscureText: hide, decoration: InputDecoration(labelText: 'Password', prefixIcon: const Icon(Icons.lock_outline), suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility_off_outlined : Icons.visibility_outlined), onPressed: () => setState(() => hide = !hide)))),
                  ],
                  if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12))),
                  if (info != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(info!, style: const TextStyle(color: Color(0xFF4FA36B), fontSize: 12))),
                  const SizedBox(height: 14),
                  FilledButton(onPressed: busy ? null : submit, child: busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(mode == 'signup' ? 'Sign up' : mode == 'forgot' ? 'Send reset email' : 'Log in')),
                  if (mode == 'login') TextButton(onPressed: () => setState(() { mode = 'forgot'; err = null; info = null; }), child: const Text('Forgot password?')),
                ]),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => setState(() { mode = mode == 'login' ? 'signup' : 'login'; err = null; info = null; }),
                child: Text(mode == 'login' ? 'New here? Create an account' : 'Back to log in'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
