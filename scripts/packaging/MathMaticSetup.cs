using System;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Diagnostics;
using System.Windows.Forms;
using Microsoft.Win32;

namespace MathMaticSetup
{
    public class SetupForm : Form
    {
        private const string AppName = "Math-Matic";
        private const string AppVersion = "beta_4";

        private TextBox _dirBox;
        private CheckBox _desktopChk;
        private CheckBox _launchChk;
        private ProgressBar _progress;
        private Label _statusLbl;
        private Button _installBtn;
        private Button _cancelBtn;

        public SetupForm()
        {
            Text = AppName + " (" + AppVersion + ") Setup";
            ClientSize = new Size(490, 315);
            StartPosition = FormStartPosition.CenterScreen;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            BackColor = Color.FromArgb(14, 22, 38);
            ForeColor = Color.FromArgb(237, 242, 250);

            var topBar = new Panel
            {
                Dock = DockStyle.Top,
                Height = 4,
                BackColor = Color.FromArgb(244, 185, 66)
            };
            Controls.Add(topBar);

            var title = new Label
            {
                Text = "MATH-MATIC  (" + AppVersion + ")",
                Font = new Font("Segoe UI", 16f, FontStyle.Bold),
                ForeColor = Color.FromArgb(244, 185, 66),
                Location = new Point(24, 20),
                AutoSize = true
            };
            Controls.Add(title);

            var subtitle = new Label
            {
                Text = "The Cozy Number Factory  •  Windows Playtest Installer",
                Font = new Font("Segoe UI", 9.5f),
                ForeColor = Color.FromArgb(148, 163, 184),
                Location = new Point(25, 52),
                AutoSize = true
            };
            Controls.Add(subtitle);

            var dirLbl = new Label
            {
                Text = "Install folder (no admin rights required):",
                Font = new Font("Segoe UI", 9.5f),
                Location = new Point(24, 88),
                AutoSize = true
            };
            Controls.Add(dirLbl);

            string defaultDir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Math-Matic"
            );

            _dirBox = new TextBox
            {
                Text = defaultDir,
                Location = new Point(24, 112),
                Size = new Size(350, 26),
                BackColor = Color.FromArgb(20, 31, 51),
                ForeColor = Color.White,
                BorderStyle = BorderStyle.FixedSingle
            };
            Controls.Add(_dirBox);

            var browseBtn = new Button
            {
                Text = "Browse...",
                Location = new Point(382, 111),
                Size = new Size(84, 26),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(30, 44, 72),
                ForeColor = Color.White
            };
            browseBtn.FlatAppearance.BorderColor = Color.FromArgb(56, 78, 115);
            browseBtn.Click += delegate
            {
                using (var dlg = new FolderBrowserDialog())
                {
                    dlg.SelectedPath = _dirBox.Text;
                    if (dlg.ShowDialog(this) == DialogResult.OK)
                        _dirBox.Text = dlg.SelectedPath;
                }
            };
            Controls.Add(browseBtn);

            _desktopChk = new CheckBox
            {
                Text = "Create Desktop shortcut",
                Checked = true,
                Location = new Point(24, 150),
                AutoSize = true
            };
            Controls.Add(_desktopChk);

            _launchChk = new CheckBox
            {
                Text = "Launch Math-Matic after installing",
                Checked = true,
                Location = new Point(24, 176),
                AutoSize = true
            };
            Controls.Add(_launchChk);

            _progress = new ProgressBar
            {
                Location = new Point(24, 210),
                Size = new Size(442, 14),
                Style = ProgressBarStyle.Continuous,
                Minimum = 0,
                Maximum = 100,
                Value = 0
            };
            Controls.Add(_progress);

            _statusLbl = new Label
            {
                Text = "Ready to install.",
                Font = new Font("Segoe UI", 9f),
                ForeColor = Color.FromArgb(76, 201, 240),
                Location = new Point(24, 230),
                Size = new Size(442, 20)
            };
            Controls.Add(_statusLbl);

            _installBtn = new Button
            {
                Text = "Install",
                Font = new Font("Segoe UI", 10f, FontStyle.Bold),
                Location = new Point(280, 264),
                Size = new Size(98, 34),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(244, 185, 66),
                ForeColor = Color.FromArgb(11, 17, 30)
            };
            _installBtn.FlatAppearance.BorderSize = 0;
            _installBtn.Click += OnInstallClick;
            Controls.Add(_installBtn);

            _cancelBtn = new Button
            {
                Text = "Cancel",
                Location = new Point(386, 264),
                Size = new Size(80, 34),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(30, 44, 72),
                ForeColor = Color.White
            };
            _cancelBtn.FlatAppearance.BorderColor = Color.FromArgb(56, 78, 115);
            _cancelBtn.Click += delegate { Close(); };
            Controls.Add(_cancelBtn);
        }

        private void OnInstallClick(object sender, EventArgs e)
        {
            string targetDir = _dirBox.Text.Trim();
            if (string.IsNullOrWhiteSpace(targetDir))
            {
                MessageBox.Show(this, "Please choose an install folder.", Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }

            _installBtn.Enabled = false;
            _cancelBtn.Enabled = false;
            _statusLbl.Text = "Extracting game files...";
            _progress.Value = 10;
            Application.DoEvents();

            try
            {
                Directory.CreateDirectory(targetDir);
                var asm = Assembly.GetExecutingAssembly();
                using (Stream resStream = asm.GetManifestResourceStream("MathMatic.payload.zip"))
                {
                    if (resStream == null)
                        throw new InvalidOperationException("Embedded game payload not found.");

                    using (var archive = new ZipArchive(resStream, ZipArchiveMode.Read))
                    {
                        int total = Math.Max(1, archive.Entries.Count);
                        int done = 0;
                        foreach (var entry in archive.Entries)
                        {
                            string destPath = Path.Combine(targetDir, entry.FullName);
                            if (string.IsNullOrEmpty(entry.Name))
                            {
                                Directory.CreateDirectory(destPath);
                            }
                            else
                            {
                                string parent = Path.GetDirectoryName(destPath);
                                if (!string.IsNullOrEmpty(parent))
                                    Directory.CreateDirectory(parent);
                                entry.ExtractToFile(destPath, true);
                            }
                            done++;
                            _progress.Value = 10 + (int)(70.0 * done / total);
                            Application.DoEvents();
                        }
                    }
                }

                string exePath = Path.Combine(targetDir, "Math-Matic.exe");

                _statusLbl.Text = "Writing uninstaller and shortcuts...";
                _progress.Value = 85;
                Application.DoEvents();

                string uninstPath = Path.Combine(targetDir, "Uninstall-MathMatic.cmd");
                File.WriteAllText(uninstPath,
                    "@echo off\r\n" +
                    "echo Uninstalling Math-Matic...\r\n" +
                    "del /f /q \"%USERPROFILE%\\Desktop\\Math-Matic.lnk\" 2>nul\r\n" +
                    "del /f /q \"%APPDATA%\\Microsoft\\Windows\\Start Menu\\Programs\\Math-Matic.lnk\" 2>nul\r\n" +
                    "reg delete \"HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\Math-Matic\" /f 2>nul\r\n" +
                    "start \"\" /b cmd /c \"timeout /t 2 /nobreak >nul & rmdir /s /q \"\"%~dp0\"\"\"\r\n" +
                    "echo Math-Matic uninstalled.\r\n"
                );

                string startLink = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.Programs),
                    "Math-Matic.lnk"
                );
                CreateShortcut(startLink, exePath, targetDir, "Math-Matic - The Cozy Number Factory");

                if (_desktopChk.Checked)
                {
                    string deskLink = Path.Combine(
                        Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),
                        "Math-Matic.lnk"
                    );
                    CreateShortcut(deskLink, exePath, targetDir, "Math-Matic - The Cozy Number Factory");
                }

                using (var key = Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall\Math-Matic"))
                {
                    if (key != null)
                    {
                        key.SetValue("DisplayName", AppName + " (" + AppVersion + ")");
                        key.SetValue("DisplayVersion", AppVersion);
                        key.SetValue("Publisher", AppName);
                        key.SetValue("InstallLocation", targetDir);
                        key.SetValue("UninstallString", "\"" + uninstPath + "\"");
                        key.SetValue("NoModify", 1, RegistryValueKind.DWord);
                        key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                    }
                }

                _progress.Value = 100;
                _statusLbl.Text = "Installed successfully!";
                Application.DoEvents();

                if (_launchChk.Checked && File.Exists(exePath))
                {
                    Process.Start(new ProcessStartInfo(exePath) { WorkingDirectory = targetDir, UseShellExecute = true });
                }

                MessageBox.Show(this, "Math-Matic (" + AppVersion + ") installed cleanly to:\n" + targetDir, Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                Close();
            }
            catch (Exception ex)
            {
                _statusLbl.Text = "Error: " + ex.Message;
                MessageBox.Show(this, "Installation failed:\n" + ex.Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
                _installBtn.Enabled = true;
                _cancelBtn.Enabled = true;
            }
        }

        private static void CreateShortcut(string shortcutPath, string targetPath, string workingDir, string description)
        {
            Type shellType = Type.GetTypeFromProgID("WScript.Shell");
            if (shellType == null) return;
            object shell = Activator.CreateInstance(shellType);
            object shortcut = shellType.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { shortcutPath });
            Type scType = shortcut.GetType();
            scType.InvokeMember("TargetPath", BindingFlags.SetProperty, null, shortcut, new object[] { targetPath });
            scType.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, shortcut, new object[] { workingDir });
            scType.InvokeMember("Description", BindingFlags.SetProperty, null, shortcut, new object[] { description });
            scType.InvokeMember("Save", BindingFlags.InvokeMethod, null, shortcut, null);
        }

        [STAThread]
        public static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new SetupForm());
        }
    }
}
