// Build a portable GitHub Pages field notebook from the public report and journal excerpts.
import {execFileSync} from 'node:child_process';
import {readFileSync, writeFileSync} from 'node:fs';
import {join, resolve} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const read = file => readFileSync(join(root, file), 'utf8');
const save = (file, data) => writeFileSync(join(root, file), data);
if (process.argv.length !== 3) throw new Error('Usage: node tools/site/build.mjs PATH_TO_NOCTURNE_SDK');
const sdk = resolve(process.argv[2]);
const pin = '96e9301b84535bb3b3f6fdde2a4bedd14857954c';
if (execFileSync('git', ['-C', sdk, 'rev-parse', 'HEAD'], {encoding:'utf8'}).trim() !== pin)
    throw new Error('Check out the Nocturne SDK revision in docs/SITE.md');
const {renderMarkdown, escapeHtml: esc} = await import(pathToFileURL(join(sdk,'site/markdown.mjs')));
const article = renderMarkdown(read('docs/RESEARCH.md'));
const events = JSON.parse(read('evidence/boot-events.json'));
const rows = events.map(({start, end, event, note}) => {
    const first = (start / 100).toFixed(2);
    const time = start === end ? first : first + '–' + (end / 100).toFixed(2);
    return '<li><span class="timestamp">' + time + ' s</span><div><strong>' + esc(event)
        + '</strong><p>' + esc(note) + '</p></div></li>';
});
const notebook = read('docs/templates/notebook.html').replace('{{events}}',rows.join('\n'));
const report = '<div class="docline"><span>Technical report</span><span>30 November 2026</span></div>'
    + article.html;
const topics = [
    ['what-ran-on-hardware','Hardware observations'], ['gnome-login-keyring','GNOME Login keyring'],
    ['arch-changes-for-kait2en','KaiT2en Arch port'], ['catalina-apfs-compatibility','APFS compatibility'],
    ['thunderbolt-target-disk-mode','Target Disk Mode'],
    ['ssh-certificates-and-platform-passkeys','SSH and passkeys'], ['using-the-release-files','Release files'],
];
for (const [id] of topics) if (!article.headings.some(h => h.id === id)) throw new Error('Missing report section ' + id);
function page(name, content, isReport) {
    const nav = (href, label, current) => '<a href="' + href + '"' + (current ? ' aria-current="page"' : '') + '>' + label + '</a>';
    const sectionLinks = topics.map(([id,label]) => nav('report.html#' + id, label)).join('');
    const outline = '<nav aria-label="Notebook index"><h2>Notebook index</h2>'
        + nav('index.html#boot','Cold-boot sequence') + nav('index.html#findings','Findings and controls')
        + nav('index.html#artifacts','Sources and artifacts') + '<h2>Report sections</h2>' + sectionLinks + '</nav>';
    const system = '<div class="system"><h2>Test system</h2><dl><dt>Model</dt><dd>MacBookPro16,1</dd>'
        + '<dt>Host kernel</dt><dd>Arch Linux 7.3.5</dd><dt>Native control</dt><dd>Catalina 10.15.7<br>build 19H15</dd></dl></div>';
    return `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="theme-color" content="#202637"><title>${name} · T2 Research</title><meta name="description" content="Public research notes on Touch ID, keybags and encrypted APFS on an Intel T2 Mac.">
<link rel="stylesheet" href="assets/site.css"></head>
<body><a class="skip" href="#main">Skip to content</a><header class="mast"><div class="bar"><a class="brand" href="index.html"><span>T2 Research</span></a>
<nav aria-label="Primary">${nav('index.html','Notebook',!isReport)}${nav('report.html','Technical report',isReport)}${nav('../evidence/summary.json','Evidence ↗')}</nav></div></header>
<div class="layout"><aside class="rail">${outline}${system}</aside>
<details class="mobile-index"><summary>Contents and test system</summary>${outline}${system}</details>
<main id="main" class="${isReport ? 'report' : 'notebook'}">${content}</main></div>
<footer class="foot"><span>Intel T2 hardware research</span><a href="https://github.com/arf-io/nocturne-sdk">Nocturne SDK ↗</a></footer></body></html>\n`;
}
save('docs/index.html', page('Field notebook', notebook, false));
save('docs/report.html', page('Technical report', report, true));
