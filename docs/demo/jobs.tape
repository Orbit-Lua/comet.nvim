# The jobs GIF: a palette stops a running job with Ctrl-C, answers the question
# of another job, and runs a Git command from a page with completion. Run it
# through record.lua, which supplies the output and the session that the hidden
# line enters.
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

# Beat 2: run a job that does not end. The second pass shows that it runs.
Type ":Jobs"
Enter
Wait+Screen /Project Jobs/
Sleep 1s
Enter
Wait+Screen /todo\.md[^$]*todo\.md/
Sleep 1500ms

# Beat 3: stop it.
Ctrl+C
Wait+Screen /Process Terminated by User/
Sleep 2s

# Beat 4: a job asks a question. The output panel sends the answer.
Down
Sleep 400ms
Enter
Wait+Screen /What now>/
Sleep 1500ms
Ctrl+L
Sleep 300ms
Type "i"
Wait+Screen /stdin>/
Sleep 500ms
Type "clean"
Sleep 500ms
Enter
Wait+Screen /Removing notes\.md/
Wait+Screen /Output Main \[Done\]/
Sleep 2500ms

# Beat 5: a command-entry page completes the name of a Git command.
Escape
Sleep 400ms
Down
Sleep 400ms
Enter
Wait+Screen /Git command/
Sleep 800ms
Type "sta"
Wait+Screen /stash/
Sleep 1200ms
Ctrl+N
Sleep 600ms
Tab
Sleep 600ms
Type " --short"
Sleep 600ms
Enter
Wait+Screen /\$ git status --short\s/
Wait+Screen /\[Done\]/
Sleep 3s

Hide
Escape
Sleep 200ms
Escape
Sleep 200ms
Type ":qa!"
Enter
Wait
Type "exit"
Enter
Sleep 500ms
