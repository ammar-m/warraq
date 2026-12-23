property levelNames : {"خفيف — أعلى جودة", "متوسط — موصى به", "قوي — أصغر حجم"}
property levelKeys : {"light", "medium", "strong"}

on run
	try
		set picked to choose file with prompt "اختر ملف PDF أو أكثر لضغط صوره:" of type {"com.adobe.pdf"} with multiple selections allowed
	on error number -128
		return
	end try
	compressFiles(picked)
end run

on open droppedItems
	compressFiles(droppedItems)
end open

on compressFiles(theItems)
	set pdfPaths to {}
	repeat with anItem in theItems
		set p to POSIX path of anItem
		if p ends with ".pdf" or p ends with ".PDF" or p ends with ".Pdf" then set end of pdfPaths to p
	end repeat
	if (count of pdfPaths) is 0 then
		display dialog "ما فيه ملفات PDF بين اللي اخترتها." buttons {"تمام"} default button 1 with title "ضغط PDF" with icon caution
		return
	end if
	
	set choice to choose from list levelNames with title "ضغط PDF" with prompt "اختر قوة الضغط:" default items {item 2 of levelNames} OK button name "اضغط" cancel button name "إلغاء"
	if choice is false then return
	set levelKey to "medium"
	repeat with i from 1 to count of levelNames
		if (item i of levelNames) is (item 1 of choice) then set levelKey to item i of levelKeys
	end repeat
	
	set scriptPath to POSIX path of (path to resource "pdf_compress.py")
	set cmd to "/usr/bin/python3 -B -W ignore " & quoted form of scriptPath & " --level " & levelKey
	repeat with p in pdfPaths
		set cmd to cmd & " " & quoted form of p
	end repeat
	
	display notification "جاري ضغط الصور…" with title "ضغط PDF"
	try
		with timeout of 3600 seconds
			set report to do shell script cmd
		end timeout
	on error errText
		display dialog "صار خطأ:" & return & return & errText buttons {"تمام"} default button 1 with title "ضغط PDF" with icon stop
		return
	end try
	set answer to display dialog report buttons {"أظهر في Finder", "تمام"} default button 2 with title "ضغط PDF"
	if button returned of answer is "أظهر في Finder" then
		do shell script "open -R " & quoted form of (item 1 of pdfPaths)
	end if
end compressFiles

