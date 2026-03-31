"==============================================================================
"  File:         transparent.vim
"  Description:  gVim 窗口半透明插件 (支持 Windows/Linux/macOS)
"                + 动态透明度设置对话框
"  Version:      2.0
"==============================================================================

if exists('g:loaded_transparent') || !has('gui_running')
    finish
endif
let g:loaded_transparent = 1

" 默认透明度值 (0-255, 255不透明)
if !exists('g:transparent_alpha')
    let g:transparent_alpha = 230
endif

" 是否在启动时自动设置透明度
if !exists('g:transparent_auto')
    let g:transparent_auto = 1
endif

" 窗口焦点时重新设置透明度（某些窗口管理器可能重置）
if !exists('g:transparent_focus_refresh')
    let g:transparent_focus_refresh = 0
endif

" 核心函数: 设置透明度
function! transparent#Set(alpha)
    if a:alpha < 0 || a:alpha > 255
        echoerr "透明度值必须在 0-255 之间"
        return
    endif

    " 更新全局变量，方便对话框显示当前值
    let g:transparent_alpha = a:alpha

    if has('python3')
        python3 << EOF
import vim
import sys
import platform

alpha = int(vim.eval('a:alpha'))

def set_transparency_windows(hwnd, alpha):
    import ctypes
    from ctypes import wintypes

    user32 = ctypes.windll.user32
    style = user32.GetWindowLongW(hwnd, -20)  # GWL_EXSTYLE
    if style & 0x80000 == 0:  # WS_EX_LAYERED
        user32.SetWindowLongW(hwnd, -20, style | 0x80000)
    user32.SetLayeredWindowAttributes(hwnd, 0, alpha, 0x2)  # LWA_ALPHA

def set_transparency_linux(window_id, alpha):
    import subprocess
    opacity_hex = hex(int(alpha / 255.0 * 0xffffffff))
    try:
        subprocess.run(['xprop', '-id', str(window_id),
                        '-f', '_NET_WM_WINDOW_OPACITY', '32c',
                        '-set', '_NET_WM_WINDOW_OPACITY', opacity_hex],
                       check=True, capture_output=True)
    except (subprocess.CalledProcessError, FileNotFoundError):
        try:
            subprocess.run(['transset-df', '--id', str(window_id),
                            str(alpha/255.0)], check=True)
        except (subprocess.CalledProcessError, FileNotFoundError):
            vim.command('echo "Linux: 请安装 xprop 或 transset-df 以设置透明度"')

def set_transparency_macos(window_id, alpha):
    import subprocess
    try:
        subprocess.run(['osascript', '-e',
                        f'tell application "System Events" to set opacity of window 1 of process "gVim" to {alpha/255.0}'],
                       check=True, capture_output=True)
    except (subprocess.CalledProcessError, FileNotFoundError):
        vim.command('echo "macOS: 需要授予辅助功能权限或使用其他工具"')

try:
    window_id = int(vim.eval('v:windowid'))
except:
    window_id = None

if window_id is None:
    vim.command('echoerr "无法获取窗口 ID，请确保 Vim 版本支持 v:windowid"')
else:
    system = platform.system()
    if system == 'Windows':
        set_transparency_windows(window_id, alpha)
    elif system == 'Linux':
        set_transparency_linux(window_id, alpha)
    elif system == 'Darwin':
        set_transparency_macos(window_id, alpha)
    else:
        vim.command('echo "不支持的操作系统"')
EOF
    else
        echoerr "需要 Python3 支持 (vim 编译时启用 +python3)"
        return
    endif
endfunction

" 动态设置对话框 (使用 tkinter)
function! transparent#Dialog()
    if !has('python3')
        echoerr "需要 Python3 支持"
        return
    endif

    python3 << EOF
import vim
import tkinter as tk
from tkinter import ttk

def apply_opacity():
    """从界面获取透明度值并应用"""
    try:
        val = int(entry_var.get())
        if val < 0:
            val = 0
        elif val > 255:
            val = 255
    except ValueError:
        val = 230  # 默认值
    # 更新 Vim 变量
    vim.command(f"let g:transparent_alpha = {val}")
    vim.command(f"call transparent#Set({val})")
    root.destroy()

def on_scale_changed(event=None):
    """滑块变化时更新输入框"""
    val = scale.get()
    entry_var.set(str(val))

def on_entry_changed(event=None):
    """输入框变化时更新滑块，并可选实时应用"""
    try:
        val = int(entry_var.get())
        if 0 <= val <= 255:
            scale.set(val)
            # 如果希望实时预览，取消下一行注释
            # vim.command(f"call transparent#Set({val})")
    except ValueError:
        pass

# 获取当前透明度值
try:
    current_alpha = int(vim.eval('g:transparent_alpha'))
except:
    current_alpha = 230

# 创建窗口
root = tk.Tk()
root.title("gVim 透明度设置")
root.resizable(False, False)
root.attributes('-topmost', True)  # 置顶

# 设置样式
frame = ttk.Frame(root, padding="10")
frame.grid(row=0, column=0, sticky=(tk.W, tk.E, tk.N, tk.S))

# 滑块
ttk.Label(frame, text="透明度 (0=完全透明, 255=不透明):").grid(row=0, column=0, columnspan=2, sticky=tk.W, pady=5)
scale = ttk.Scale(frame, from_=0, to=255, orient=tk.HORIZONTAL, length=300)
scale.set(current_alpha)
scale.grid(row=1, column=0, columnspan=2, pady=5)
scale.bind("<ButtonRelease-1>", on_scale_changed)
scale.bind("<B1-Motion>", on_scale_changed)  # 拖动时实时更新数值

# 数值输入框
entry_var = tk.StringVar()
entry_var.set(str(current_alpha))
entry = ttk.Entry(frame, textvariable=entry_var, width=5)
entry.grid(row=1, column=2, padx=10)
entry.bind("<KeyRelease>", on_entry_changed)

# 按钮
button_frame = ttk.Frame(frame)
button_frame.grid(row=2, column=0, columnspan=3, pady=10)
ttk.Button(button_frame, text="应用", command=apply_opacity).pack(side=tk.LEFT, padx=5)
ttk.Button(button_frame, text="取消", command=root.destroy).pack(side=tk.LEFT, padx=5)

# 让窗口居中显示
root.update_idletasks()
x = (root.winfo_screenwidth() // 2) - (root.winfo_width() // 2)
y = (root.winfo_screenheight() // 2) - (root.winfo_height() // 2)
root.geometry(f"+{x}+{y}")

root.mainloop()
EOF
endfunction

" 内部命令封装
function! s:SetTransparent(...)
    if a:0 == 0
        let alpha = g:transparent_alpha
    else
        let alpha = a:1
    endif
    call transparent#Set(alpha)
endfunction

" 用户命令: :Transparent [alpha]
command! -nargs=? Transparent call <SID>SetTransparent(<f-args>)
command! TransparentDialog call transparent#Dialog()

" 启动时自动设置
if g:transparent_auto
    call s:SetTransparent()
endif

" 可选: 焦点恢复
if g:transparent_focus_refresh
    augroup TransparentFocus
        autocmd!
        autocmd FocusGained * call s:SetTransparent()
    augroup END
endif