"""把当前工程和 Windows 试玩版分别打包。Python 标准库即可，默认不写工程以外的位置。"""
from __future__ import annotations

import argparse
import hashlib
from pathlib import Path
import re
import shutil
import subprocess
from zipfile import ZipFile, ZIP_DEFLATED
import datetime as dt

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build'
VERSION = re.search(r'config/version="([0-9.]+)"', (ROOT / 'project.godot').read_text(encoding='utf8'))[1]
ROOT_FILES = ('.editorconfig', '.gitattributes', '.gitignore', 'README.md', 'export_presets.cfg',
              'icon.svg', 'icon.svg.import', 'project.godot')
SOURCE_DIRS = ('artwork','asset','data','docs','scenes','scripts','tests','tools','preview')
IGNORE = {'.godot','.git','.idea','.vscode','__pycache__','node_modules','venv','.venv'}
ALLOWED = {'.gd','.uid','.tscn','.tres','.gdshader','.cfg','.import','.py','.ps1','.md','.svg','.png','.jpg',
           '.webp','.ttf','.otf','.aseprite','.json','.wav','.ogg','.txt','.csv','.bbcode',
           '.nsi','.ico','.bmp'}


def source_files():
    for file in ROOT_FILES:
        if (ROOT / file).is_file():
            yield ROOT / file
    for name in SOURCE_DIRS:
        for file in sorted((ROOT / name).rglob('*')):
            rel = file.relative_to(ROOT)
            if any(p in IGNORE for p in rel.parts) or not file.is_file() or file.is_symlink():
                continue
            if file.suffix.lower() in ALLOWED or file.name == '.gdignore':
                yield file
    if (OUT / '.gdignore').is_file():
        yield OUT / '.gdignore'


def pack(name, files, base, prefix):
    dst = OUT / ('IronRaven-' + VERSION + '-' + name + '.zip')
    temp = dst.with_suffix('.zip.part')
    with ZipFile(temp, 'w', compression=ZIP_DEFLATED, compresslevel=6) as package:
        for file in files:
            rel = file.relative_to(base).as_posix()
            package.write(file, prefix + '/' + rel)
    with ZipFile(temp) as verify:
        bad = verify.testzip()
        if bad is not None:
            raise RuntimeError('Bad CRC for ' + bad)
        count = len(verify.namelist())
    temp.replace(dst)
    print(dst.name, count, 'files', dst.stat().st_size, 'bytes')
    return dst


def build_installer(compiler):
    """Compile the same four Windows files into a per-user NSIS installer."""
    makensis = shutil.which(compiler)
    if not makensis:
        raise RuntimeError('找不到 makensis.exe，请在 --installer 后指定 NSIS 编译器的完整路径。')
    target = OUT / f'IronRaven-{VERSION}-Windows-x64-Setup.exe'
    temp = target.with_suffix('.part.exe')
    script = ROOT / 'tools/installer/IronRaven.nsi'
    subprocess.run([makensis, '/V2', '/WX', '/INPUTCHARSET', 'UTF8',
                    f'/DVERSION={VERSION}', f'/DOUTPUT={temp}', str(script)], check=True)
    temp.replace(target)
    print(target.name, target.stat().st_size, 'bytes')
    return target


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--extract-check', action='store_true',
                        help='解包到本工程 .godot 下的全新目录，方便无缓存测试')
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--source-only', action='store_true')
    mode.add_argument('--installer', nargs='?', const='makensis.exe', metavar='MAKENSIS',
                      help='同时生成 Windows 安装包，可指定 makensis.exe 路径')
    args = parser.parse_args()
    OUT.mkdir(exist_ok=True)
    source = pack('Source', source_files(), ROOT, 'IronRaven')
    if not args.source_only:
        w = OUT / 'Windows'
        if not (w/'IronRaven.exe').is_file():
            raise RuntimeError('先导出 Windows Desktop 预设。')
        for source_name in ['Godot-LICENSE.txt','Godot-COPYRIGHT.txt']:
            shutil.copyfile(ROOT / 'docs/licenses' / source_name, w/source_name)
        shutil.copyfile(ROOT / 'docs/Windows试玩说明.txt', w/'README.txt')
        bundle_files = [w / file for file in ['IronRaven.exe','Godot-LICENSE.txt','Godot-COPYRIGHT.txt','README.txt']]
        win = pack('Windows-x64',bundle_files,w,'IronRaven')
        if args.installer:
            files = (source, win, build_installer(args.installer))
        else:
            files = (source, win, w/'IronRaven.exe', ROOT/'preview/IronRaven.mp4')
        with (OUT/'SHA256SUMS.txt').open('w',encoding='utf8') as handle:
            for file in files:
                if file.exists():
                    with file.open('rb') as f:
                        tag = hashlib.file_digest(f,'sha256').hexdigest()
                    filename = file.relative_to(OUT).as_posix() if file.is_relative_to(OUT) else '../'+file.relative_to(ROOT).as_posix()
                    handle.write(tag+'  '+filename+'\n')
    if args.extract_check:
        parent = ROOT / '.godot' / 'clean_check' / dt.datetime.now().strftime('%Y%m%d_%H%M%S_%f')
        parent.mkdir(parents=True,exist_ok=False)
        with ZipFile(source) as z:
            z.extractall(parent)
        print('SOURCE_DIR=' + str(parent/'IronRaven'))


if __name__ == '__main__':
    main()
