import ctypes
from ctypes import wintypes

kernel = ctypes.WinDLL("kernel32", use_last_error=True)
dbghelp = ctypes.WinDLL("dbghelp", use_last_error=True)
VOID = ctypes.c_void_p


class Address(ctypes.Structure):
    _fields_ = [("offset", ctypes.c_uint64), ("segment", ctypes.c_uint16), ("mode", ctypes.c_uint32)]


class Frame(ctypes.Structure):
    _fields_ = [("pc", Address), ("back", Address), ("frame", Address), ("stack", Address), ("store", Address), ("table", VOID), ("params", ctypes.c_uint64 * 4), ("far", ctypes.c_int), ("virtual", ctypes.c_int), ("reserved", ctypes.c_uint64 * 3), ("help", ctypes.c_byte * 112)]


class Module(ctypes.Structure):
    _fields_ = [("size", ctypes.c_uint32), ("base", ctypes.c_uint64), ("image", ctypes.c_uint32), ("stamp", ctypes.c_uint32), ("check", ctypes.c_uint32), ("symbols", ctypes.c_uint32), ("kind", ctypes.c_uint32), ("name", ctypes.c_char * 32), ("rest", ctypes.c_byte * 2000)]


class Symbol(ctypes.Structure):
    _fields_ = [("size", ctypes.c_uint32), ("type", ctypes.c_uint32), ("reserved", ctypes.c_uint64 * 2), ("index", ctypes.c_uint32), ("length", ctypes.c_uint32), ("module", ctypes.c_uint64), ("flags", ctypes.c_uint32), ("value", ctypes.c_uint64), ("address", ctypes.c_uint64), ("register", ctypes.c_uint32), ("scope", ctypes.c_uint32), ("tag", ctypes.c_uint32), ("name_length", ctypes.c_uint32), ("longest", ctypes.c_uint32), ("name", ctypes.c_char * 256)]


kernel.OpenProcess.restype = kernel.OpenThread.restype = VOID
kernel.OpenProcess.argtypes = kernel.OpenThread.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
for call in (kernel.SuspendThread, kernel.ResumeThread, kernel.CloseHandle):
    call.argtypes = [VOID]
kernel.GetThreadContext.argtypes = [VOID, VOID]
dbghelp.SymInitializeW.argtypes = [VOID, ctypes.c_wchar_p, wintypes.BOOL]
dbghelp.SymRefreshModuleList.argtypes = [VOID]
dbghelp.SymGetModuleBase64.restype = ctypes.c_uint64
dbghelp.SymGetModuleBase64.argtypes = [VOID, ctypes.c_uint64]
dbghelp.SymFunctionTableAccess64.restype = VOID
dbghelp.SymFunctionTableAccess64.argtypes = [VOID, ctypes.c_uint64]
dbghelp.SymFromAddr.argtypes = [VOID, ctypes.c_uint64, ctypes.POINTER(ctypes.c_uint64), VOID]
dbghelp.StackWalk64.argtypes = [wintypes.DWORD, VOID, VOID, VOID, VOID, VOID, VOID, VOID, VOID]


class Stacks:
    def __init__(self, pid):
        self.process = kernel.OpenProcess(0x1F0FFF, False, pid)
        self.ok = bool(dbghelp.SymInitializeW(self.process, None, True))
        self.names = {}

    def module(self, address):
        base = dbghelp.SymGetModuleBase64(self.process, address)
        if base and base not in self.names:
            path = ctypes.create_unicode_buffer(400)
            psapi = ctypes.WinDLL("psapi")
            psapi.GetModuleBaseNameW.argtypes = [VOID, VOID, ctypes.c_wchar_p, wintypes.DWORD]
            psapi.GetModuleBaseNameW(self.process, base, path, 400)
            self.names[base] = path.value or "?"
        return base, self.names.get(base, "?")

    def of(self, thread_id):
        thread = kernel.OpenThread(0x1FFFFF, False, thread_id)
        if not thread or not self.ok:
            return [f"no access {ctypes.get_last_error()}"]
        room = ctypes.create_string_buffer(1232 + 16)
        context = (ctypes.addressof(room) + 15) & ~15
        ctypes.c_uint32.from_address(context + 0x30).value = 0x10000B
        kernel.SuspendThread(thread)
        found = []
        try:
            if not kernel.GetThreadContext(thread, context):
                return [f"no context {ctypes.get_last_error()}"]
            frame = Frame()
            for part, at in ((frame.pc, 0xF8), (frame.stack, 0x98), (frame.frame, 0xA0)):
                part.offset, part.mode = ctypes.c_uint64.from_address(context + at).value, 3
            access, module = ctypes.cast(dbghelp.SymFunctionTableAccess64, VOID), ctypes.cast(dbghelp.SymGetModuleBase64, VOID)
            while len(found) < 48 and dbghelp.StackWalk64(0x8664, self.process, thread, ctypes.byref(frame), context, None, access, module, None):
                address = frame.pc.offset
                if not address:
                    break
                base, name = self.module(address)
                symbol, away = Symbol(), ctypes.c_uint64()
                symbol.size, symbol.longest = 88, 255
                known = dbghelp.SymFromAddr(self.process, address, ctypes.byref(away), ctypes.byref(symbol)) and away.value < 0x2000
                found.append(f"{name}+{address - base:#x}" + (f" {symbol.name.decode(errors='replace')}+{away.value:#x}" if known else ""))
        finally:
            kernel.ResumeThread(thread)
            kernel.CloseHandle(thread)
        return found
