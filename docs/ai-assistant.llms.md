# Using this with an AI assistant

The repository includes a skill for AI assistants, `skills/mlrwp-splice/SKILL.md`: a set of instructions an assistant loads when a task involves these data sets. With it, an assistant working in your own project knows to:

- split the data at a valuation date: train only on what was known then, and keep what happened after it as the hold-out, out of the model;
- download data sets by their id with the repository’s helpers, in R, pandas or polars, rather than writing its own reader;
- read the three tables correctly: time conventions, the transaction types, which columns leak the future;
- score a forecast against the actual outstanding, with reported claims and the IBNR separately;
- simulate new data with the repository’s code, avoiding SPLICE’s traps.

The skill points to the repository’s code and this site; it holds no code of its own. It is a single Markdown file, so read it before installing it: it is in the repository at [`skills/mlrwp-splice/SKILL.md`](https://github.com/MLRWP/mlrwp-splice/blob/main/skills/mlrwp-splice/SKILL.md).

## Installing it

Skills are an open format, [Agent Skills](https://agentskills.io/specification): a folder holding a `SKILL.md` file. Each assistant looks for skills in its own places, and a skill installed in one does not appear in another.

### Claude Code

Copy the skill’s folder into your personal skills folder, for every project:

``` sh
git clone https://github.com/MLRWP/mlrwp-splice.git
mkdir -p ~/.claude/skills
cp -R mlrwp-splice/skills/mlrwp-splice ~/.claude/skills/
```

or into one project’s `.claude/skills/` folder, and commit it there so others working on the project get it too. If the skill does not appear, start a new session. See [Claude Code’s skills documentation](https://code.claude.com/docs/en/skills).

### The Claude apps (claude.ai and desktop)

Download `mlrwp-splice.zip` from the [release](https://github.com/MLRWP/mlrwp-splice/releases/tag/v0.1) (a zip of the skill’s folder), upload it under **Customize \> Skills**, and switch it on. Custom skills need code execution switched on. See [creating custom skills](https://support.claude.com/en/articles/12512198-creating-custom-skills).

The apps run code in a sandbox, which may not reach GitHub. If the assistant cannot download a data set, download the zip yourself and give it the file.

### Other assistants

Other agent tools read the same format, each from its own folders. For example, according to their documentation:

- **OpenAI Codex** reads skills from `.agents/skills` in a repository or `~/.agents/skills` (see [Codex skills](https://developers.openai.com/codex/skills)).
- **Gemini CLI** reads skills from `.gemini/skills` or `.agents/skills` in a workspace, or the same folders under your home folder (see [Gemini CLI skills](https://geminicli.com/docs/cli/skills/)).

Copy the `skills/mlrwp-splice` folder into one of those places.

## Without a skill

- This site publishes every page as Markdown for assistants, listed in [`llms.txt`](https://mlrwp.github.io/mlrwp-splice/llms.txt). Point an assistant at it, or at a page such as the [data dictionary](https://mlrwp.github.io/mlrwp-splice/data-dictionary.llms.md).
- Whatever an assistant writes, check that it cut the data before fitting, and that nothing it fits reads `actual_outstanding()`, the columns the cut drops, or the snapshot’s five future columns.

## Working on the repository

For assistants (and people) changing the repository itself, `AGENTS.md` at its root holds the instructions: the layout, how to build the data and the site, and the rules, such as that the R, pandas and polars helpers must agree exactly. Claude Code reads it through `CLAUDE.md`.
