@python -x "%~f0" & pause & exit /b
# Python -x skips the Windows launcher above. Keep this file standalone.
import ctypes
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


def main():
    adb = os.getenv("ADB") or shutil.which("adb") or r"D:\Android\Sdk\platform-tools\adb.exe"
    devices = subprocess.check_output([adb, "devices", "-l"], encoding="utf-8")
    quests = [line.split()[0] for line in devices.splitlines()
              if re.search(r"\sdevice\s.*model:\S*Quest", line, re.I)]
    if len(quests) != 1:
        raise RuntimeError("请只连接一台 Quest，并在头显内允许 USB 调试。")

    command = [adb, "-s", quests[0]]
    listing = subprocess.check_output(
        command + ["shell", "cd /sdcard/Oculus/VideoShots || exit 1; "
                   "for f in ./*.[mM][pP]4; do if [ -f \"$f\" ]; then "
                   "stat -c '%Y %s %n' \"$f\" || exit 1; fi; done"],
        encoding="utf-8")
    if not listing.strip():
        raise RuntimeError("头显中没有找到 MP4 录屏。")
    rows = (line.split(" ", 2) for line in listing.splitlines())
    _, size, name = max((int(t), int(s), Path(f).name) for t, s, f in rows)

    folder = ctypes.create_unicode_buffer(260)
    if ctypes.windll.shell32.SHGetFolderPathW(None, 0x10, None, 0, folder):
        raise RuntimeError("无法定位 Windows 桌面。")
    target = Path(folder.value) / name
    print(f"正在复制 {name}，请保持头显连接。", flush=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as temp:
        partial = Path(temp) / "recording.part"
        subprocess.run(command + ["pull", "/sdcard/Oculus/VideoShots/" + name,
                                  str(partial)], check=True)
        if not size or partial.stat().st_size != size:
            raise RuntimeError("文件大小不符，请停止录制后重试。")
        # Windows rename refuses to overwrite an existing desktop file.
        dest = target
        index = 1
        while dest.exists():
            dest = target.with_name(f"{target.stem} ({index}).mp4")
            index += 1
        partial.rename(dest)
    print(f"已保存到 {dest}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.CalledProcessError, ValueError) as exc:
        raise SystemExit(f"提取失败，请检查 ADB 和头显连接。{exc}")
