-- Backgrounded so Finicky's hand-off returns at once; hunk-pr-tab can wait on Rex and gh.
on open location theURL
	do shell script "\"$HOME/.local/bin/hunk-pr-tab\" " & quoted form of theURL & " >/dev/null 2>&1 &"
end open location
