on run
  launchInGhostty({})
end run

on open theFiles
  launchInGhostty(theFiles)
end open

on launchInGhostty(theFiles)
  set fileArgs to ""
  set workDir to POSIX path of (path to home folder)
  if (count of theFiles) > 0 then
    set firstPath to POSIX path of (item 1 of theFiles)
    set workDir to do shell script "dirname " & quoted form of firstPath
    repeat with aFile in theFiles
      set fileArgs to fileArgs & " " & quoted form of (POSIX path of aFile)
    end repeat
  end if
  set pathPrefix to "$HOME/.local/share/mise/shims:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin"
  set shellCmd to "export PATH=\"" & pathPrefix & ":$PATH\"; cd " & quoted form of workDir & " && exec nvim" & fileArgs
  do shell script "open -na /Applications/Ghostty.app --args -e /bin/sh -c " & quoted form of shellCmd
end launchInGhostty
