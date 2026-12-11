# The README GIF: a palette of Git tasks runs a job, filters, stages two marked
# files on a nested page, closes and opens again with its query and output; the
# shell then shows the staged files. Run it through record.lua, which supplies
# the output and the session that the hidden line enters.
# Each Wait+Screen names text that only its beat shows. A beat that fails ends
# the tape with an error, and the recorder publishes nothing.

Set Shell bash
Set FontSize 15
Set LetterSpacing 0
Set FontFamily "FiraCode Nerd Font"
Set Width 1280
Set Height 720
Set Padding 24
Set Theme "TokyoNight"
Set TypingSpeed 60ms
Set WaitPattern /^\$\s*$/
Set WaitTimeout 30s

Hide
Type 'source "$COMET_DEMO_ENTER"'
Enter
Wait
Type "clear"
Enter
Wait
Show

# Beat 1: open a file.
Type "nvim README.md"
Enter
Wait+Screen /Field notes/
Sleep 1s

# Beat 2: open the palette.
Type ":Tasks"
Enter
Wait+Screen /Project Tasks/
Sleep 1s

# Beat 3: run a job. Only Git prints "?? ".
Enter
Wait+Screen /\?\? todo\.md/
Wait+Screen /Output Main \[Done\]/
Sleep 2500ms

# Beat 4: filter to one row, then open its nested page.
Type "stage"
Sleep 500ms
Enter
Wait+Screen /Output Stage files/
Sleep 1s

# Beat 5: mark two files and stage them.
Tab
Sleep 400ms
Tab
Wait+Screen /Stage files \(2 selected\)/
Sleep 500ms
Enter
Wait+Screen /\$ git add -- notes\.md todo\.md/
Wait+Screen /Output Stage files \[Done\]/
Sleep 2500ms

# Beat 6: go back to the root page, which keeps its output, and close.
Escape
Wait+Screen /Output Main \[Done\]/
Sleep 1500ms
Escape
Sleep 1s

# Beat 7: open again. The query and the output of beat 3 are back. Clear the
# query and run the job again. Only Git prints "A  ".
Type ":Tasks"
Enter
Wait+Screen /Project Tasks/
Wait+Screen / stage +│/
Sleep 1500ms
Ctrl+U
Wait+Screen / Log +│/
Sleep 1s
Enter
Wait+Screen /A  todo\.md/
Wait+Screen /Output Main \[Done\]/
Sleep 2500ms

# Beat 8: the shell shows the staged files.
Escape
Sleep 400ms
Type ":q"
Enter
Wait
Type "git status --short"
Enter
Wait+Screen /git status --short\s+A  notes\.md\s+A  todo\.md/
Sleep 2500ms

Hide
Type "exit"
Enter
Sleep 500ms
