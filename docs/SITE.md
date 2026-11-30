# Research notebook

Open [the notebook](index.html) from a complete checkout, or serve the repository root with `python3 -m http.server 8791 --bind 127.0.0.1`. The root index opens the notebook. Its links resolve to the files in `tools/` and `evidence/`. To publish on GitHub Pages, select **Deploy from a branch → main → /(root)**. [GitHub Pages settings](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site)

The notebook combines [the HTML template](templates/notebook.html) with [six journal observations](../evidence/boot-events.json). The [technical report](RESEARCH.md) is rendered with the pinned Nocturne Markdown renderer. Both pages work offline.

Run the following from the repository root with Git and Node.js installed.

```sh
work=$(mktemp -d)
git clone https://github.com/arf-io/nocturne-sdk.git "$work/sdk"
git -C "$work/sdk" checkout --detach 96e9301b84535bb3b3f6fdde2a4bedd14857954c
node tools/site/build.mjs "$work/sdk"
```
