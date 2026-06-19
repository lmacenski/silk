# silk
Powerful CLI Based Linux Search Utility

# Command Arguments

| Option | Alternative   | Description                                                              |
|--------|---------------|--------------------------------------------------------------------------|
| -W     | --word        | Isolate specific whole words only.                                       |
| -i     | --ignore-case | Perform case-insensitive searches.                                       |
| -r     | --regex       | Explicitly interpret pattern as a Regular Expression (default behavior). |
| -F     | --literal     | Treat the pattern strictly as a plain fixed string.                      |
| -m     | --multiline   | Perform multiline matching (requires pcregrep).                          |
| -C N   | --context N   | Print N context lines before and after every match.                      |
| -A N   | --after N     | Print N context lines trailing the match.                                |
| -B N   | --before N    | Print N context lines leading up to the match.                           |


| Option  | Alternative | Description                                                      |
|---------|-------------|------------------------------------------------------------------|
| -e EXT  | --ext EXT   | Limit the search scope to specific file extensions (repeatable). |
|         | --hidden    | Search through hidden folders and files (e.g., .env).            |
| -<NAME> |             | Exclude specific subdirectories matching <NAME> (repeatable).    |


| Option | Alternative   | Description                                                     |
|--------|---------------|-----------------------------------------------------------------|
|        | --files       | Print file paths only rather than matched contents.             |
|        | --count       | Return aggregated match counts grouped per file.                |
|        | --max N       | Impose an upper threshold limit of N total matches.             |
|        | --no-color    | Strips out terminal escape characters (ideal for piping text).  |
|        | --json        | Outputs structural details formatted as JSON text.              |
|        | --relative    | Simplifies paths relative to the designated root folder.        |
|        | --unique      | De-duplicates identical lines within the final response stream. |
|        | --sort <mode> | Sort files by name, total matches, or absolute file size.       |


| Option | Alternative    | Description                                                             |
|--------|----------------|-------------------------------------------------------------------------|
|        | --replace STR  | Performs in-place text replacement substituting with STR.               |
|        | --dry-run      | Preview matches and replacement targets without mutating files.         |
|        | --backup       | Generates a .silk.bak version before changing files.                    |
|        | --confirm-each | Interactive mode that prompts before modifying individual files.        |
|        | --git          | Restricts scanning exclusively to Git-tracked source trees.             |
|        | --open         | Open matches using VSCode (code) or your global $EDITOR.                |
|        | --watch        | Live directory observer loop that refreshes results (uses inotifywait). |
