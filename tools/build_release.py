"""Build release/NgcFarm_Buff-<version>.zip from the TOC (version and file list) and Media/ (textures), Bindings.xml and LICENSE."""
import pathlib
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
NAME = 'NgcFarm_Buff'


def main():
    toc = (ROOT / f'{NAME}.toc').read_text(encoding='utf-8')
    version = next(l.split(':', 1)[1].strip() for l in toc.splitlines() if l.startswith('## Version'))
    files = [l.strip().replace('\\', '/') for l in toc.splitlines() if l.strip().endswith('.lua')]
    out = ROOT / 'release' / f'{NAME}-{version}.zip'
    out.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
        z.write(ROOT / f'{NAME}.toc', f'{NAME}/{NAME}.toc')
        for name in files + ['Bindings.xml', 'LICENSE']:
            z.write(ROOT / name, f'{NAME}/{name}')
        textures = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / 'Media').glob('*.tga'))
        for name in textures:
            z.write(ROOT / name, f'{NAME}/{name}')
    print(f'{out.relative_to(ROOT)}: {len(files)} Lua files, {len(textures)} textures, Bindings.xml, LICENSE')


if __name__ == '__main__':
    main()
