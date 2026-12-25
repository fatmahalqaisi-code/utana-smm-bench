param(
    [Parameter(Mandatory)][int]$BrowserPid,
    [Parameter(Mandatory)][string]$BaseUrl,
    [Parameter(Mandatory)][string]$RelativePath,
    [Parameter(Mandatory)][string]$Href
)
# Chrome's UIA control view folds some text nodes into their parent hyperlink.
# Read its rendered text range without changing focus or using the clipboard.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$window = (Get-Process -Id $BrowserPid).MainWindowHandle
$root = [Windows.Automation.AutomationElement]::FromHandle($window)
$id = [Windows.Automation.AutomationElement]::AutomationIdProperty
$filter = [Windows.Automation.PropertyCondition]::new($id, 'RootWebArea')
$docs = $root.FindAll([Windows.Automation.TreeScope]::Descendants, $filter)
$value = [Windows.Automation.ValuePattern]::Pattern
if ($docs.Count -ne 1 -or !$docs[0].GetCurrentPattern($value).Current.Value.StartsWith("$BaseUrl/")) {
    throw 'Expected the local SimKedin document'
}
$node = $docs[0]
$walker = [Windows.Automation.TreeWalker]::ControlViewWalker
foreach ($index in $RelativePath.Split('.')) {
    $node = $walker.GetFirstChild($node)
    for ($i = 0; $i -lt [int]$index; $i++) { $node = $walker.GetNextSibling($node) }
}
if ($node.Current.ControlType -ne [Windows.Automation.ControlType]::Hyperlink -or
    $node.GetCurrentPattern($value).Current.Value -cne $Href) {
    throw 'Link changed before its text could be verified'
}
$text = $docs[0].GetCurrentPattern([Windows.Automation.TextPattern]::Pattern)
[Console]::Write($text.RangeFromChild($node).GetText(-1))
