"""Windows 系统内录。运行 python record_system_audio.py，按回车保存到桌面。"""

import ctypes as ct
from contextlib import ExitStack, closing, contextmanager
from datetime import datetime
from pathlib import Path
import struct
import sys
import threading
import time
from uuid import UUID


FRAME_BYTES = 8  # 两个 32 位浮点采样
MAX_FRAMES = (2**32 - 64) // FRAME_BYTES
LOOPBACK = 0x00020000
AUTOCONVERTPCM = 0x80000000
SILENT = 0x2
TIMESTAMP_ERROR = 0x4


def desktop():
    path = ct.create_unicode_buffer(260)
    # CSIDL_DESKTOPDIRECTORY 也能找到重定向到 OneDrive 的桌面。
    ct.oledll.shell32.SHGetFolderPathW(None, 0x10, None, 0, path)
    return Path(path.value)


def method(index, name, *args):
    """按 Windows SDK 中的 COM 接口顺序绑定方法，自动检查 HRESULT。"""
    return ct.WINFUNCTYPE(ct.HRESULT, *args)(index, name)


@contextmanager
def loopback():
    ptr, uint, duration = ct.c_void_p, ct.c_uint32, ct.c_int64
    ole = ct.oledll.ole32
    release = ct.WINFUNCTYPE(ct.c_ulong)(2, "Release")
    with ExitStack() as cleanup:
        ole.CoInitializeEx(None, 2)
        cleanup.callback(ct.windll.ole32.CoUninitialize)

        def interface(create, *args):
            obj = ptr()
            create(*args, ct.byref(obj))
            cleanup.callback(release, obj)
            return obj

        devices = interface(
            ole.CoCreateInstance,
            UUID("bcde0395-e52f-467c-8e3d-c4579291692e").bytes_le, None, 1,
            UUID("a95664d2-9614-4f35-a746-de8db63617e6").bytes_le,
        )
        # eRender, eConsole 指向系统默认播放设备。
        device = interface(method(4, "GetDefaultAudioEndpoint", uint, uint, ptr),
                           devices, 0, 0)
        client = interface(method(3, "Activate", ptr, uint, ptr, ptr), device,
                           UUID("1cb9ad4c-dbfa-4c32-b178-c2f568a703b2").bytes_le, 1, None)
        mix = ptr()
        method(8, "GetMixFormat", ptr)(client, ct.byref(mix))
        cleanup.callback(ct.windll.ole32.CoTaskMemFree, mix)
        _, channels, rate = struct.unpack("<HHI", ct.string_at(mix, 8))
        stereo = struct.pack("<HHIIHHH", 3, 2, rate, rate * FRAME_BYTES, FRAME_BYTES, 32, 0)
        flags = LOOPBACK | (AUTOCONVERTPCM if channels != 2 else 0)
        method(3, "Initialize", uint, uint, duration, duration, ptr, ptr)(
            client, 0, flags, 2_000_000, 0, stereo, None)
        capture = interface(method(14, "GetService", ptr, ptr), client,
                            UUID("c8adbd64-e71e-48a0-a4de-185c395cd317").bytes_le)
        yield client, capture, rate


def header(rate, frames):
    # WAVE_FORMAT_IEEE_FLOAT，fact 块记录每声道的采样数。
    size = frames * FRAME_BYTES
    return struct.pack("<4sI4s4sIHHIIHHH4sII4sI",
                       b"RIFF", 50 + size, b"WAVE", b"fmt ", 18, 3, 2,
                       rate, rate * FRAME_BYTES, FRAME_BYTES, 32, 0,
                       b"fact", 4, frames, b"data", size)


class Recording:
    """边录边写，达到 RIFF 大小上限时自动换文件。"""

    def __init__(self, folder, rate):
        self.folder = folder
        self.rate = rate
        self.name = datetime.now().strftime("系统录音_%Y%m%d_%H%M%S")
        self.part = 0
        self.frames = 0
        self.file = None
        self.new_file()

    def new_file(self):
        while True:
            self.part += 1
            suffix = "" if self.part == 1 else f"_{self.part}"
            path = self.folder / f"{self.name}{suffix}.wav"
            try:
                self.file = path.open("xb")
                break
            except FileExistsError:
                continue
        self.start = self.frames
        self.file.write(header(self.rate, 0))
        print(f"录音文件  {path}", flush=True)

    def write(self, data):
        while data:
            remaining = MAX_FRAMES - (self.frames - self.start)
            if not remaining:
                self.close()
                self.new_file()
                remaining = MAX_FRAMES
            chunk = data[:remaining * FRAME_BYTES]
            self.file.write(chunk)
            self.frames += len(chunk) // FRAME_BYTES
            data = data[len(chunk):]

    def pad_to(self, target):
        while self.frames < target:
            self.write(bytes(min(target - self.frames, self.rate) * FRAME_BYTES))

    def close(self):
        if self.file and not self.file.closed:
            with self.file:
                self.file.seek(0)
                self.file.write(header(self.rate, self.frames - self.start))


def wait_for_enter(stop):
    try:
        input()
    except EOFError:
        pass
    finally:
        stop.set()


def record(client, capture, output):
    ptr = ct.c_void_p
    get_buffer = method(3, "GetBuffer", ptr, ptr, ptr, ptr, ptr)
    release_buffer = method(4, "ReleaseBuffer", ct.c_uint32)
    data, count, flags, timestamp = ptr(), ct.c_uint32(), ct.c_uint32(), ct.c_uint64()
    stop = threading.Event()
    method(10, "Start")(client)
    start = time.perf_counter_ns()
    try:
        print(f"正在内录  {output.rate} Hz  双声道  32 位浮点 WAV")
        print("按回车停止并保存，输入 exit 后回车也可以。", flush=True)
        threading.Thread(target=wait_for_enter, args=(stop,), daemon=True).start()
        while True:
            get_buffer(capture, ct.byref(data), ct.byref(count), ct.byref(flags),
                       None, ct.byref(timestamp))
            if not count.value:
                if stop.is_set():
                    break
                # 长时间无人播放时也分批写入静音，预留超过设备缓冲区的时间。
                elapsed = (time.perf_counter_ns() - start) * output.rate // 10**9
                if elapsed - output.frames > output.rate // 2:
                    output.pad_to(elapsed - output.rate // 4)
                stop.wait(0.005)
                continue
            try:
                size = count.value * FRAME_BYTES
                packet = bytes(size) if flags.value & SILENT else ct.string_at(data, size)
            finally:
                release_buffer(capture, count)
            # 没有程序播放声音时，WASAPI 可能停止送包。按 QPC 时间补回静音。
            now = time.perf_counter_ns()
            stamp = timestamp.value * 100
            if flags.value & TIMESTAMP_ERROR or not start <= stamp <= now:
                stamp = now - count.value * 10**9 // output.rate
            target = (stamp - start) * output.rate // 10**9
            if target - output.frames > output.rate // 50:
                output.pad_to(target)
            output.write(packet)
    except KeyboardInterrupt:
        pass
    finally:
        end = time.perf_counter_ns()
        method(11, "Stop")(client)
    output.pad_to((end - start) * output.rate // 10**9)


def main():
    if sys.platform != "win32":
        sys.exit("此脚本需要 Windows。")
    with loopback() as (client, capture, rate):
        with closing(Recording(desktop(), rate)) as output:
            record(client, capture, output)
        print(f"已保存，共 {output.frames / rate:.2f} 秒。")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        sys.exit(f"内录失败，请检查默认播放设备和桌面写入权限。\n{error}")
