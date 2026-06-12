property gSrcIDs : {}
property gDestIDs : {}

property gPendingTargets : {}

property gLog : {}
property gMigrated : 0
property gSkipped : 0

on run
	set gSrcIDs to {}
	set gDestIDs to {}
	set gPendingTargets to {}
	set gLog to {}
	set gMigrated to 0
	set gSkipped to 0
	set srcWSName to ""
	set destWSName to ""
	
	tell application id "com.figure53.QLab.5"
		if (count of workspaces) = 0 then
			display alert "QLab 5 has no workspace open." message "Open a QLab 5 workspace and try again."
			return
		end if
	end tell
	tell application id "com.figure53.QLab.5" to tell front workspace
		set srcWSName to q number
	end tell
	
	tell application id "com.figure53.QLab.4"
		if (count of workspaces) = 0 then
			display alert "QLab 4 has no workspace open." message "Open an empty QLab 4 workspace and try again."
			return
		end if
	end tell
	tell application id "com.figure53.QLab.4" to tell front workspace
		set destWSName to q number
	end tell
	
	set msgText to "Migrate QLab 5 to QLab 4" & return & return
	set msgText to msgText & "Source (QLab 5):      \"" & srcWSName & "\"" & return
	set msgText to msgText & "Destination (QLab 4): \"" & destWSName & "\"" & return & return
	set msgText to msgText & "- Audio output routing will be cleared; re-assign manually." & return
	set msgText to msgText & "- QLab 5-only features (spatial audio, playlists, overrides) will be dropped." & return
	set msgText to msgText & "- Cues will be appended to the destination workspace."
	set choice to button returned of (display dialog msgText buttons {"Cancel", "Migrate"} default button "Migrate" with title "QLab 5 to 4 Migrator")
	if choice = "Cancel" then return
	
	set srcListIDs to {}
	set srcListNames to {}
	tell application id "com.figure53.QLab.5" to tell front workspace
		repeat with aList in cue lists
			set end of srcListIDs to uniqueID of aList
			set end of srcListNames to q number of aList
		end repeat
	end tell
	
	repeat with i from 1 to count of srcListIDs
		set srcListID to item i of srcListIDs
		set srcListName to item i of srcListNames
		set destListID to my getOrCreateDestList(srcListName, i)
		my registerIDPair(srcListID, destListID)
		my migrateChildren(srcListID, destListID)
	end repeat
	
	my resolveAllTargets()
	
	my showReport(srcWSName, destWSName)
end run


on getOrCreateDestList(listName, listIndex)
	set destID to ""
	tell application id "com.figure53.QLab.4" to tell front workspace
		set existingLists to cue lists
		if listIndex is less than or equal to (count of existingLists) then
			set theList to item listIndex of existingLists
			try
				set q number of theList to listName
			end try
			set destID to uniqueID of theList
		else
			try
				make type "Cue List"
				set theList to last item of cue lists
				set q number of theList to listName
				set destID to uniqueID of theList
			on error
				set theList to first item of cue lists
				set destID to uniqueID of theList
				set end of gLog to "WARNING: Could not create cue list \"" & listName & "\" -- cues appended to first list."
			end try
		end if
	end tell
	return destID
end getOrCreateDestList

on createDestCue(cueType, destParentID)
	set newID to ""
	tell application id "com.figure53.QLab.4" to tell front workspace
		try
			make type cueType
			set newCue to last item of (selected as list)
			set newID to uniqueID of newCue
			
			-- Move to correct parent: try as group cue first, then cue list
			set moved to false
			try
				set destParent to cue id destParentID
				move cue id newID of parent of newCue to end of destParent
				set moved to true
			end try
			if moved is false then
				repeat with aList in cue lists
					if uniqueID of aList = destParentID then
						move cue id newID of parent of newCue to end of aList
						set moved to true
						exit repeat
					end if
				end repeat
			end if
		on error errMsg
			set end of gLog to "ERROR: Could not create \"" & cueType & "\" cue: " & errMsg
			set gSkipped to gSkipped + 1
			set newID to ""
		end try
	end tell
	return newID
end createDestCue

on migrateChildren(srcParentID, destParentID)
	set childData to {}
	tell application id "com.figure53.QLab.5" to tell front workspace
		set theChildren to {}
		try
			set theChildren to cues of (cue id srcParentID)
		on error
			repeat with aList in cue lists
				if uniqueID of aList = srcParentID then
					set theChildren to cues of aList
					exit repeat
				end if
			end repeat
		end try
		repeat with aCue in theChildren
			set end of childData to {uniqueID of aCue, q type of aCue}
		end repeat
	end tell
	
	repeat with aPair in childData
		my migrateCue(item 1 of aPair, item 2 of aPair, destParentID)
	end repeat
end migrateChildren

on migrateCue(srcID, cueType, destParentID)
	set cProps to my readCommonProps(srcID)
	
	if cueType = "Group" then
		my migrateGroupCue(srcID, cProps, destParentID)
	else if cueType = "Audio" then
		my migrateAudioCue(srcID, cProps, destParentID)
	else if cueType = "Video" then
		my migrateVideoCue(srcID, cProps, destParentID)
	else if cueType = "Mic" then
		my migrateMicCue(srcID, cProps, destParentID)
	else if cueType = "Fade" then
		my migrateFadeCue(srcID, cProps, destParentID)
	else if cueType = "Network" then
		my migrateNetworkCue(srcID, cProps, destParentID)
	else if cueType = "Script" then
		my migrateScriptCue(srcID, cProps, destParentID)
	else if cueType = "MIDI" then
		my migrateMIDICue(srcID, cProps, destParentID)
	else if cueType = "MIDI File" then
		my migrateMIDIFileCue(srcID, cProps, destParentID)
	else if cueType = "Camera" then
		my migrateCameraCue(srcID, cProps, destParentID)
	else if cueType = "GoTo" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Start" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Stop" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Pause" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Arm" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Disarm" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Load" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Reset" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Devamp" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Target" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Wait" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Memo" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Text" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Timecode" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else if cueType = "Light" then
		my migrateSimpleCue(srcID, cueType, cProps, destParentID)
	else
		set end of gLog to "SKIPPED: Unknown type \"" & cueType & "\" for \"" & (cName of cProps) & "\" -- replaced with Memo."
		set gSkipped to gSkipped + 1
		my migrateSimpleCue(srcID, "Memo", cProps, destParentID)
	end if
end migrateCue

on readCommonProps(srcID)
	set rName to ""
	set rNumber to ""
	set rColor to "none"
	set rNotes to ""
	set rPreWait to 0.0
	set rPostWait to 0.0
	set rContinueMode to "do_not_continue"
	set rArmed to true
	set rFlagged to false
	set rTargetUID to ""
	set rFilePath to ""
	
	tell application id "com.figure53.QLab.5" to tell front workspace
		set c to cue id srcID
		try
			set rName to q name of c
			set rNumber to q number of c
			try
				set rColor to q color of c
			end try
			set rNotes to notes of c
			set rPreWait to pre wait of c
			set rPostWait to post wait of c
			try
				set cm to continue mode of c
				if cm is auto_continue then
					set rContinueMode to "auto_continue"
				else if cm is auto_follow then
					set rContinueMode to "auto_follow"
				end if
			end try
			set rArmed to armed of c
			set rFlagged to flagged of c
			try
				set t to cue target of c
				set rTargetUID to uniqueID of t
			end try
			try
				set ft to file target of c
				set rFilePath to POSIX path of ft
			end try
		end try
	end tell
	
	return {cName:rName, cNumber:rNumber, cColor:rColor, cNotes:rNotes, cPreWait:rPreWait, cPostWait:rPostWait, cContinueMode:rContinueMode, cArmed:rArmed, cFlagged:rFlagged, cTargetUID:rTargetUID, cFilePath:rFilePath}
end readCommonProps



on applyCommonProps(destID, cProps)
	tell application id "com.figure53.QLab.4" to tell front workspace
		set c to cue id destID
		try
			set q name of c to (cName of cProps)
			if (cNumber of cProps) is not "" then set q number of c to (cNumber of cProps)
			try
				set q color of c to (cColor of cProps)
			end try
			set notes of c to (cNotes of cProps)
			set pre wait of c to (cPreWait of cProps)
			set post wait of c to (cPostWait of cProps)
			try
				if (cContinueMode of cProps) = "auto_continue" then
					set continue mode of c to auto_continue
				else if (cContinueMode of cProps) = "auto_follow" then
					set continue mode of c to auto_follow
				else
					set continue mode of c to do_not_continue
				end if
			end try
			set armed of c to (cArmed of cProps)
			set flagged of c to (cFlagged of cProps)
		end try
	end tell
end applyCommonProps



on applyFileTarget(destID, posixPath, cueName)
	if posixPath = "" then return
	tell application id "com.figure53.QLab.4" to tell front workspace
		try
			set file target of (cue id destID) to POSIX file posixPath
		on error errMsg
			set end of gLog to "WARNING: Could not set file for \"" & cueName & "\": " & errMsg
		end try
	end tell
end applyFileTarget



on registerIDPair(srcID, destID)
	set end of gSrcIDs to srcID
	set end of gDestIDs to destID
end registerIDPair

on lookupDestID(srcID)
	repeat with i from 1 to count of gSrcIDs
		if item i of gSrcIDs = srcID then return item i of gDestIDs
	end repeat
	return ""
end lookupDestID

on queueTarget(destCueID, srcTargetUID)
	if srcTargetUID is not "" then
		set end of gPendingTargets to {destCueID, srcTargetUID}
	end if
end queueTarget



on resolveAllTargets()
	repeat with aPair in gPendingTargets
		set dID to item 1 of aPair
		set sSrcTarget to item 2 of aPair
		set mappedID to my lookupDestID(sSrcTarget)
		if mappedID is not "" then
			tell application id "com.figure53.QLab.4" to tell front workspace
				try
					set cue target of (cue id dID) to (cue id mappedID)
				on error errMsg
					set end of gLog to "WARNING: Could not set target on cue " & dID & ": " & errMsg
				end try
			end tell
		else
			set end of gLog to "WARNING: Target not found for dest cue " & dID & " (src target: " & sSrcTarget & ")"
		end if
	end repeat
end resolveAllTargets



on migrateGroupCue(srcID, cProps, destParentID)
	set gModeName to "start_first"
	tell application id "com.figure53.QLab.5" to tell front workspace
		try
			set m to mode of (cue id srcID)
			if m is timeline then
				set gModeName to "timeline"
			else if m is start_first_and_enter then
				set gModeName to "start_first_and_enter"
			else if m is start_random then
				set gModeName to "start_random"
			else if m is playlist then
				set gModeName to "playlist"
			end if
		end try
	end tell
	
	
	if gModeName = "playlist" then
		set end of gLog to "NOTE: Group \"" & (cName of cProps) & "\" mode \"playlist\" is QLab 5-only -- reset to start first and go to next cue."
		set gModeName to "start_first"
	end if
	
	set destID to my createDestCue("Group", destParentID)
	if destID = "" then return
	
	my applyCommonProps(destID, cProps)
	tell application id "com.figure53.QLab.4" to tell front workspace
		try
			if gModeName = "timeline" then
				set mode of (cue id destID) to timeline
			else if gModeName = "start_first_and_enter" then
				set mode of (cue id destID) to fire_first_enter_group
			else if gModeName = "start_random" then
				set mode of (cue id destID) to fire_random
			else
				set mode of (cue id destID) to fire_first_go_to_next_cue
			end if
		end try
	end tell
	
	my registerIDPair(srcID, destID)
	set gMigrated to gMigrated + 1
	
	
	my migrateChildren(srcID, destID)
end migrateGroupCue



on migrateAudioCue(srcID, cProps, destParentID)
	set aRate to 1.0
	set aLoop to false
	set aStart to 0.0
	set aEnd to 0.0
	set aPitchShift to false
	
	tell application id "com.figure53.QLab.5" to tell front workspace
		set c to cue id srcID
		try
			set aRate to rate of c
			set aLoop to infinite loop of c
			set aStart to start time of c
			set aEnd to end time of c
			try
				set aPitchShift to pitch shift of c
			end try
		end try
	end tell
	
	set destID to my createDestCue("Audio", destParentID)
	if destID = "" then return
	
	my applyCommonProps(destID, cProps)
	my applyFileTarget(destID, cFilePath of cProps, cName of cProps)
	
	tell application id "com.figure53.QLab.4" to tell front workspace
		set c to cue id destID
		try
			set rate of c to aRate
			set infinite loop of c to aLoop
			set start time of c to aStart
			if aEnd > 0 then set end time of c to aEnd
			try
				set pitch shift of c to aPitchShift
			end try
		end try
	end tell
	
	my registerIDPair(srcID, destID)
	set gMigrated to gMigrated + 1
	set end of gLog to "NOTE: Audio \"" & (cName of cProps) & "\" -- output routing cleared, re-assign in QLab 4."
end migrateAudioCue



on migrateVideoCue(srcID, cProps, destParentID)
	set vRate to 1.0
	set vLoop to false
	set vStart to 0.0
	set vEnd to 0.0
	set vFullScreen to true
	set vLayer to 0
	
	tell application id "com.figure53.QLab.5" to tell front workspace
		set c to cue id srcID
		try
			set vRate to rate of c
			set vLoop to infinite loop of c
			set vStart to start time of c
			set vEnd to end time of c
			set vFullScreen to full screen of c
			set vLayer to layer of c
		end try
	end tell
	
	set destID to my createDestCue("Video", destParentID)
	if destID = "" then return
	
	my applyCommonProps(destID, cProps)
	my applyFileTarget(destID, cFilePath of cProps, cName of cProps)
	
	tell application id "com.figure53.QLab.4" to tell front workspace
		set c to cue id destID
		try
			set rate of c to vRate
			set infinite loop of c to vLoop
			set start time of c to vStart
			if vEnd > 0 then set end time of c to vEnd
			set full screen of c to vFullScreen
			set layer of c to vLayer
		end try
	end tell
	
	my registerIDPair(srcID, destID)
	set gMigrated to gMigrated + 1
	set end of gLog to "NOTE: Video \"" & (cName of cProps) & "\" -- spatial audio routing dropped."
end migrateVideoCue



on migrateMicCue(srcID, cProps, destParentID)
	set destID to my createDestCue("Mic", destParentID)
	if destID = "" then return
	my applyCommonProps(destID, cProps)
	my registerIDPair(srcID, destID)
	set gMigrated to gMigrated + 1
	set end of gLog to "NOTE: Mic \"" & (cName of cProps) & "\" -- audio input patch dropped, re-assign in QLab 4."
end migrateMicCue



on migrateFadeCue(srcID, cProps, destParentID)
	set fDuration to 0.0
	set fStopWhenDone to false
	
	tell application id "com.figure53.QLab.5" to tell front workspace
		set c to cue id srcID
		try
			set fDuration to duration of c
			set fStopWhenDone to stop target when done of c
		end try
	end tell
	
	set destID to my createDestCue("Fade", destParentID)
	if destID = "" then return
	
	my applyCommonProps(destID, cProps)
	
	tell application id "com.figure53.QLab.4" to tell front workspace
		set c to cue id destID
		try
			set duration of c to fDuration
			set stop target when done of c to fStopWhenDone
		end try
	end tell
	
	my queueTarget(destID, cTargetUID of cProps)
	my registerIDPair(srcID, destID)
	set gMigrated to gMigrated + 1
	set end of gLog to "NOTE: Fade \"" & (cName of cProps) & "\" -- spatial audio path data dropped."
end migrateFadeCue



on migrateNetworkCue(srcID, cProps, destParentID)
	set nMsg to ""
	set nPatchName to ""
	
	tell application id "com.figure53.QLab.5" to tell front workspace
		set c to cue id srcID
		try
			try
				set nMsg to custom string of c
			end try
			try
				set nPatchName to network patch name of c
			end try
		end try
	end tell
	
	set destID to my createDestCue("Network", destParentID)
	if destID = "" then return
	
	my applyCommonProps(destID, cProps)
	
	tell application id "com.figure53.QLab.4" to tell front workspace
		set c to cue id destID
		try
			set osc message type of c to custom
			set custom message of c to nMsg
			try
				set patch of c to 1
			end try
		end try
	end tell
	
	if nPatchName is not "" then
		set end of gLog to "NOTE: Network \"" & (cName of cProps) & "\" -- patch \"" & nPatchName & "\" mapped to patch 1, verify in QLab 4."
	end if
	
	my registerIDPair(srcID, destID)
	set gMigrated to gMigrated + 1
end migrateNetworkCue



on migrateScriptCue(srcID, cProps, destParentID)
	set sSource to ""
	
	tell application id "com.figure53.QLab.5" to tell front workspace
		set c to cue id srcID
		try
			set sSource to script source of c
		end try
	end tell
	
	set sSource to my replaceText(sSource, "com.figure53.QLab.5", "com.figure53.QLab.4")
	
	set destID to my createDestCue("Script", destParentID)
	if destID = "" then return
	
	my applyCommonProps(destID, cProps)
	
	tell application id "com.figure53.QLab.4" to tell front workspace
		set c to cue id destID
		try
			set script source of c to sSource
		end try
	end tell
	
	set end of gLog to "NOTE: Script \"" & (cName of cProps) & "\" -- bundle ID rewritten to QLab 4; verify script logic."
	my registerIDPair(srcID, destID)
	set gMigrated to gMigrated + 1
end migrateScriptCue


on migrateMIDICue(srcID, cProps, destParentID)
	set destID to my createDestCue("MIDI", destParentID)
	if destID = "" then return
	my applyCommonProps(destID, cProps)
	tell application id "com.figure53.QLab.4" to tell front workspace
		try
			set patch of (cue id destID) to 1
		end try
	end tell
	set end of gLog to "NOTE: MIDI \"" & (cName of cProps) & "\" -- MIDI patch reset to 1, re-assign in QLab 4."
	my registerIDPair(srcID, destID)
	set gMigrated to gMigrated + 1
end migrateMIDICue

on migrateMIDIFileCue(srcID, cProps, destParentID)
	set mfRate to 1.0
	tell application id "com.figure53.QLab.5" to tell front workspace
		try
			set mfRate to rate of (cue id srcID)
		end try
	end tell
	
	set destID to my createDestCue("MIDI File", destParentID)
	if destID = "" then return
	
	my applyCommonProps(destID, cProps)
	my applyFileTarget(destID, cFilePath of cProps, cName of cProps)
	
	tell application id "com.figure53.QLab.4" to tell front workspace
		try
			set rate of (cue id destID) to mfRate
		end try
	end tell
	
	my registerIDPair(srcID, destID)
	set gMigrated to gMigrated + 1
end migrateMIDIFileCue

on migrateCameraCue(srcID, cProps, destParentID)
	set destID to my createDestCue("Camera", destParentID)
	if destID = "" then return
	my applyCommonProps(destID, cProps)
	set end of gLog to "NOTE: Camera \"" & (cName of cProps) & "\" -- camera patch dropped, re-assign in QLab 4."
	my registerIDPair(srcID, destID)
	set gMigrated to gMigrated + 1
end migrateCameraCue

on migrateSimpleCue(srcID, cueType, cProps, destParentID)
	set destID to my createDestCue(cueType, destParentID)
	if destID = "" then return
	
	my applyCommonProps(destID, cProps)
	
	if cueType = "GoTo" or cueType = "Start" or cueType = "Stop" or cueType = "Pause" then
		my queueTarget(destID, cTargetUID of cProps)
	else if cueType = "Arm" or cueType = "Disarm" or cueType = "Load" or cueType = "Reset" then
		my queueTarget(destID, cTargetUID of cProps)
	else if cueType = "Devamp" or cueType = "Target" then
		my queueTarget(destID, cTargetUID of cProps)
	end if
	
	if cueType = "Wait" then
		set wDur to 0.0
		tell application id "com.figure53.QLab.5" to tell front workspace
			try
				set wDur to duration of (cue id srcID)
			end try
		end tell
		tell application id "com.figure53.QLab.4" to tell front workspace
			try
				set duration of (cue id destID) to wDur
			end try
		end tell
	end if
	
	if cueType = "Text" then
		set end of gLog to "NOTE: Text \"" & (cName of cProps) & "\" -- text content requires manual re-entry."
	end if
	
	my registerIDPair(srcID, destID)
	set gMigrated to gMigrated + 1
end migrateSimpleCue


on replaceText(theText, findStr, replaceStr)
	set savedTID to AppleScript's text item delimiters
	set AppleScript's text item delimiters to findStr
	set theItems to text items of theText
	set AppleScript's text item delimiters to replaceStr
	set theResult to theItems as text
	set AppleScript's text item delimiters to savedTID
	return theResult
end replaceText

on showReport(srcName, destName)
	set logText to ""
	repeat with aLine in gLog
		set logText to logText & "- " & aLine & return
	end repeat
	
	set summary to "Migration complete!" & return & return
	set summary to summary & "Source (QLab 5):      \"" & srcName & "\"" & return
	set summary to summary & "Destination (QLab 4): \"" & destName & "\"" & return & return
	set summary to summary & "Cues migrated: " & gMigrated & return
	set summary to summary & "Cues skipped:  " & gSkipped
	
	if (count of gLog) > 0 then
		set summary to summary & return & return & "Items requiring manual attention:" & return & logText
	else
		set summary to summary & return & return & "No manual follow-up required."
	end if
	
	display dialog summary buttons {"OK"} default button "OK" with title "QLab 5 to 4 Migration Report"
end showReport
