. "$PSScriptRoot\helper.ps1"
Import-Module './Greeting.psd1'
# Greet the caller.
function Get-Greeting($Name) {
    return "Hello $Name"
}
class Greeting {
    [string] Message() { return 'hello' }
}
