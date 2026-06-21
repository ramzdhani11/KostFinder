import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../database/database_helper.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AuthService _authService = AuthService();
  final DatabaseHelper _db = DatabaseHelper();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;

  void _showLanguageDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pilih Bahasa'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: const Text('Indonesia'), leading: const Icon(Icons.check, color: Colors.green), onTap: () => Navigator.pop(context)),
            ListTile(title: const Text('English'), onTap: () => Navigator.pop(context)),
          ],
        ),
      ),
    );
  }

  void _showPasswordDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ganti Password'),
        content: StatefulBuilder(
          builder: (context, setDialogState) => TextField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              labelText: 'Password Baru',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility),
                onPressed: () {
                  setDialogState(() => _obscurePassword = !_obscurePassword);
                },
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () async {
              if (_passwordController.text.trim().isEmpty) return;
              final newPassword = _passwordController.text.trim();
              final user = await _authService.getCurrentUser();
              if (user != null) {
                user.password = DatabaseHelper.hashPassword(newPassword);
                await _db.updateUser(user);
                if (mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password berhasil diubah')));
                }
              }
            }, 
            style: ElevatedButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white),
            child: const Text('Simpan'),
          ),
        ],
      ),
    ).then((_) => _passwordController.clear());
  }

  void _showAboutDialog() {
    showAboutDialog(
      context: context,
      applicationName: 'KostFinder',
      applicationVersion: '1.0.0',
      applicationIcon: const Icon(Icons.home_work, size: 40, color: Colors.blue),
      children: [
        const Text('Aplikasi pencarian kos berbasis lokasi terbaik yang membantu Anda menemukan kos di area kampus.'),
      ],
    );
  }

  void _showHelpDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pusat Bantuan'),
        content: const Text('Silakan hubungi admin di support@kostfinder.com atau WA 081234567890 untuk bantuan lebih lanjut.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      backgroundColor: Colors.grey[100],
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 20),
        children: [
          _buildSectionHeader('Akun'),
          _buildSettingsTile(Icons.lock_outline, 'Ganti Password', onTap: _showPasswordDialog),
          
          const SizedBox(height: 20),
          _buildSectionHeader('Aplikasi'),
          _buildSettingsTile(Icons.language, 'Bahasa (Indonesia)', onTap: _showLanguageDialog),
          
          const SizedBox(height: 20),
          _buildSectionHeader('Lainnya'),
          _buildSettingsTile(Icons.help_outline, 'Pusat Bantuan', onTap: _showHelpDialog),
          _buildSettingsTile(Icons.info_outline, 'Tentang KostFinder', onTap: _showAboutDialog),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: Colors.grey[600],
        ),
      ),
    );
  }

  Widget _buildSettingsTile(IconData icon, String title, {bool isToggle = false, VoidCallback? onTap}) {
    return Container(
      color: Colors.white,
      child: ListTile(
        leading: Icon(icon, color: Colors.black87),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
        onTap: onTap,
      ),
    );
  }
}
