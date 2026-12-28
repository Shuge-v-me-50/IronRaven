"""运行一次隔离的、带真实 EditorInterface 的 Godot 4.8 编辑器验收。只在测试副本临时启用插件。"""
import os
import argparse
from pathlib import Path
from tempfile import TemporaryDirectory
import shutil
import subprocess
import uuid
import re
from package import ROOT, source_files


def call(godot, project, args, name):
    proc = subprocess.run(
        [godot, '--headless','--audio-driver','Dummy','--path',str(project),*args],
        capture_output=True, timeout=130, encoding='utf8', errors='replace')
    out = proc.stdout + '\n' + proc.stderr
    logdir = ROOT/'.godot/checks'
    logdir.mkdir(parents=True, exist_ok=True)
    log = logdir / (name+'.log')
    log.write_text(out, encoding='utf8')
    for line in out.splitlines():
        if 'Editor workflow:' in line or 'ERROR' in line or 'WARNING' in line:
            print(line)
    if proc.returncode != 0 or re.search(r'(?m)^(SCRIPT ERROR|ERROR|WARNING):',out):
        raise RuntimeError(f'Check failed, see {log}')
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('godot', help='Godot 4.8 executable')
    exe = parser.parse_args().godot
    root = ROOT/'.godot'
    root.mkdir(exist_ok=True)
    with TemporaryDirectory(prefix='isolated_editor_',dir=root) as td:
        project = Path(td)
        for source in source_files():
            if source.relative_to(ROOT).parts[0] not in ('scenes','data','asset','scripts','project.godot'):
                continue
            target = project/source.relative_to(ROOT)
            target.parent.mkdir(exist_ok=True, parents=True)
            shutil.copyfile(source,target)
        config = project/'project.godot'
        unique = 'IronRavenProbe_'+uuid.uuid4().hex
        params = config.read_text(encoding='utf8').replace(
            'config/custom_user_dir_name="IronRavenTactics"',f'config/custom_user_dir_name="{unique}"')
        if unique not in params:
            raise RuntimeError('Test isolation failed')
        config.write_text(params,encoding='utf8')
        print('Checking empty-cache import')
        call(exe,project,['--import'],'Editor-Import')
        plugin=project/'addons/verify_iron'
        plugin.mkdir(parents=True)
        (project/'.editor_test_only').write_text('sandbox',encoding='ascii')
        shutil.copyfile(ROOT/'tools/editor_probe.gd',plugin/'probe.gd')
        (plugin/'plugin.cfg').write_text(
            '[plugin]\nname="Iron Raven test"\ndescription="Test only"\nauthor="QA"\nversion="1.0"\nscript="probe.gd"\n',
            encoding='utf8')
        config.write_text(params+'\n[editor_plugins]\nenabled=PackedStringArray("res://addons/verify_iron/plugin.cfg")\n',encoding='utf8')
        msg=call(exe,project,['--editor','--quit-after','900'],'Editor-Workflow')
        if not re.search('Editor workflow: [1-9][0-9]* checks, 0 failures',msg):
            raise RuntimeError('No success marker from editor test plug-in')
        print('Test editor shut down normally')


if __name__=='__main__':
    main()
