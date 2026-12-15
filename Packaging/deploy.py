"""Publish only the reviewed main commit and its two verified release assets."""
import hashlib
import json
import os
import plistlib
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

repo = 'nimingzhang/spicydog'
origin = 'https://github.com/' + repo
feed = Path('build/appcast.xml')
image = Path('../SpicyDog.dmg')
assets = [image, feed]
stamp = Path('build/deploy.json')
ns = '{http://www.andymatuschak.org/xml-namespaces/sparkle}'


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def run(*args):
    subprocess.run(args, check=True)


def digest(path):
    return 'sha256:' + hashlib.sha256(path.read_bytes()).hexdigest()


def api(path, *args):
    return json.loads(output('gh', 'api', 'repos/' + repo + ('/' + path if path else ''), *args))


def release_for(tag):
    pages = json.loads(output('gh', 'api', '--paginate', '--slurp',
                              'repos/' + repo + '/releases?per_page=100'))
    matches = [r for page in pages for r in page if r['tag_name'] == tag]
    require(len(matches) <= 1, '同一标签存在多个发布记录，请检查。')
    return matches[0] if matches else None


def clean(commit):
    require(output('git', 'branch', '--show-current') == 'main' and
            output('git', 'rev-parse', 'HEAD') == commit and not output('git', 'status', '--porcelain'),
            '请先检查并提交 main 上的改动。发布脚本不会自动添加文件。')


def verify(info, tag):
    require(all(p.is_file() and not p.is_symlink() for p in assets), '缺少安装包或签名清单。')
    run('hdiutil', 'verify', '-quiet', image)
    run('codesign', '--verify', '--deep', '--strict', 'build/辣狗.app')
    channel = ET.parse(feed).find('channel')
    item = channel.find('item')
    enc = item.find('enclosure')
    require(item.findtext('description') == os.environ['SPICYDOG_NOTES'], '应用内更新说明与发布说明不一致。')
    require(channel.findtext(ns+'bundleIdentifier') == info['CFBundleIdentifier'] and
            item.findtext(ns+'version') == info['CFBundleVersion'] and
            item.findtext(ns+'shortVersionString') == tag[1:] and
            enc.get('length') == str(image.stat().st_size) and
            enc.get('url') == origin + '/releases/download/' + tag + '/' + image.name,
            '清单与当前应用或 DMG 不匹配。')
    run('swift', '-module-cache-path', 'build/module-cache', 'Packaging/Verify.swift',
        image, enc.attrib[ns+'edSignature'])


def sync_main(git, commit, new_tag=None):
    clean(commit)
    specs = [commit+':refs/heads/main']
    if new_tag:
        specs.append(commit+':'+new_tag)
    run(*git,'push','--atomic','origin',*specs)
    remote = output(*git,'ls-remote','origin','refs/heads/main').split()
    require(remote and remote[0] == commit, '推送后远端 main 与本地提交不一致。')
    for path in ('README.md','docs/tools.png','docs/plugins.png'):
        require(api('contents/'+path+'?ref='+commit)['sha'] == output('git','rev-parse',commit+':'+path),
                '远端文件核验失败 '+path)
    print('已核对 GitHub main、README 和截图', commit[:7], origin+'#readme', flush=True)


def release_notes(version):
    override = os.getenv('SPICYDOG_NOTES', '').strip()
    if override:
        return override
    sections = re.split(r'^##[ \t]+', Path('CHANGELOG.md').read_text(), flags=re.M)
    matches = [body.strip() for title, _, body in
               (section.partition('\n') for section in sections[1:]) if title.strip() == version]
    require(len(matches) == 1 and matches[0], '请在 CHANGELOG.md 中填写唯一的 ## ' + version + ' 更新说明。')
    return matches[0]


def publish():
    commit = output('git', 'rev-parse', 'HEAD')
    clean(commit)
    info = plistlib.loads(Path('Info.plist').read_bytes())
    tag = 'v' + info['CFBundleShortVersionString']
    build = int(info['CFBundleVersion'])
    require(re.fullmatch(r'v\d+\.\d+\.\d+', tag) and build > 0, '版本号无效。')
    require(info['SUFeedURL'] == origin + '/releases/latest/download/appcast.xml' and
            output('git', 'remote', 'get-url', '--push', '--all', 'origin') == origin+'.git',
            '仓库或更新地址不匹配。')
    identities = output('git','log','--format=%an <%ae>%n%cn <%ce>',commit).splitlines()
    require(set(identities) == {'SpicyDog <release@spicydog.invalid>'}, '提交身份发生变化，请先复核隐私。')
    notes = release_notes(tag[1:])
    os.environ['SPICYDOG_NOTES'] = notes
    print('SpicyDog', tag, build, commit, flush=True)
    local = sys.argv[1:] == ['--check']
    git = ['git','-c','credential.helper=','-c','credential.helper=!gh auth git-credential']
    ref = 'refs/tags/' + tag
    existing = None
    tagged = None
    target = commit
    if not local:
        require(api('')['permissions']['push'], '当前账号没有推送权限。')
        refs = {line.split()[1]:line.split()[0] for line in
                output(*git,'ls-remote',origin+'.git',ref,ref+'^{}','refs/heads/main').splitlines()}
        tagged = refs.get(ref+'^{}', refs.get(ref))
        if tagged:
            require(subprocess.run(['git','merge-base','--is-ancestor',tagged,commit]).returncode == 0,
                    '远端版本标签不属于当前分支历史，停止推送。')
            sync_main(git, commit)
            target = tagged
        existing = release_for(tag)
        if existing and not existing['draft']:
            require(tagged, '已发布版本缺少标签。')
            print('保留已发布的标签和安装包。', existing['html_url'])
            return
        if existing:
            require(existing['target_commitish'] == target, '草稿不属于当前发布提交。')
        if target != commit:
            changed = output('git','diff','--name-only',target,commit).splitlines()
            require(all(f.startswith('docs/') or f in ('README.md','RELEASE.md','Packaging/deploy.py','deploy.command')
                        for f in changed), '代码已同步，应用源码有变化，请使用新版本号发布。')
            print('正在恢复未完成的发布', tag, target[:7], flush=True)
        latest = output('gh','release','list','-R',repo,'--exclude-drafts','--exclude-pre-releases',
                        '--json','isLatest,tagName','--jq','.[] | select(.isLatest) | .tagName')
        if latest:
            require(re.fullmatch(r'v\d+\.\d+\.\d+', latest) and
                    tuple(map(int,tag[1:].split('.'))) > tuple(map(int,latest[1:].split('.'))),
                    '新版本必须高于 Latest。')
            previous = api('releases/tags/'+latest)
            if any(a['name']==feed.name for a in previous['assets']):
                old = output('gh','release','download',latest,'-R',repo,'-p',feed.name,'-O','-')
                require(build > int(ET.fromstring(old).findtext('channel/item/'+ns+'version')),
                        '请递增 CFBundleVersion。')
    state = {'commit':target,'notes':hashlib.sha256(notes.encode()).hexdigest()}
    cached = json.loads(stamp.read_text()) if stamp.exists() else {}
    if local or cached.get('state') != state or not all(
            p.exists() and cached.get(p.name)==digest(p) for p in assets):
        require(target == commit, '代码已同步，原标签的构建缓存不匹配，未修改发布资产。')
        require(not existing or not existing['assets'], '草稿已有资产且本地构建发生变化，请先核对。')
        run('bash','Tests/repository.sh')
        run('bash','build.sh')
        verify(info, tag)
        stamp.write_text(json.dumps(dict(state=state, **{p.name:digest(p) for p in assets})))
    else:
        verify(info, tag)
    clean(commit)
    if local:
        print('预检通过，未推送。')
        return
    if not tagged:
        sync_main(git, commit, ref)
    if not existing:
        existing = api('releases','-f','tag_name='+tag,'-f','target_commitish='+target,
                       '-f','name=SpicyDog '+tag,'-f','body='+notes+
                       '\n\nmacOS 13+ · '+os.uname().machine+' · 本地临时签名，未经 Apple 公证。',
                       '-F','draft=true')
    endpoint = 'releases/' + str(existing['id'])
    expected = {p.name:digest(p) for p in assets}
    uploaded = {a['name']:a.get('digest') for a in existing['assets']}
    require(uploaded.items() <= expected.items(), '草稿资产不匹配，停止发布。')
    for p in assets:
        if p.name not in uploaded:
            run('gh','release','upload',tag,str(p),'-R',repo)
    draft = api(endpoint)
    require(draft['draft'] and {a['name']:a.get('digest') for a in draft['assets']} == expected,
            '远端摘要不匹配，保留草稿。')
    published = api(endpoint,'-X','PATCH','-F','draft=false','-f','make_latest=true')
    require(not published['draft'] and api('releases/latest')['id']==published['id'],
            '请核对 Latest 状态。')
    print(published['html_url'])


if __name__ == '__main__':
    try:
        publish()
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
