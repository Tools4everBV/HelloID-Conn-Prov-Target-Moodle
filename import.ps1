#################################################
# HelloID-Conn-Prov-Target-Moodle-Import
# PowerShell V2
#################################################

# Enable TLS1.2
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12

#region functions
function Resolve-MoodleError {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [object]
        $ErrorObject
    )
    process {
        $httpErrorObj = [PSCustomObject]@{
            ScriptLineNumber = $ErrorObject.InvocationInfo.ScriptLineNumber
            Line             = $ErrorObject.InvocationInfo.Line
            ErrorDetails     = $ErrorObject.Exception.Message
            FriendlyMessage  = $ErrorObject.Exception.Message
        }
        if (-not [string]::IsNullOrEmpty($ErrorObject.ErrorDetails.Message)) {
            $httpErrorObj.ErrorDetails = $ErrorObject.ErrorDetails.Message
        }
        elseif ($ErrorObject.Exception.GetType().FullName -eq 'System.Net.WebException') {
            if ($null -ne $ErrorObject.Exception.Response) {
                $streamReaderResponse = [System.IO.StreamReader]::new($ErrorObject.Exception.Response.GetResponseStream()).ReadToEnd()
                if (-not [string]::IsNullOrEmpty($streamReaderResponse)) {
                    $httpErrorObj.ErrorDetails = $streamReaderResponse
                }
            }
        }
        try {
            $errorDetailsObject = ($httpErrorObj.ErrorDetails | ConvertFrom-Json)
            $httpErrorObj.FriendlyMessage = $httpErrorObj.ErrorDetails
        }
        catch {
            $httpErrorObj.FriendlyMessage = $httpErrorObj.ErrorDetails
            Write-Warning $_.Exception.Message
        }
        Write-Output $httpErrorObj
    }
}
#endregion

try {
    Write-Information 'Starting Moodle account entitlement import'
    $splatGetParams = @{
        Uri    = "$($actionContext.Configuration.BaseUrl)/webservice/rest/server.php?wstoken=$($actionContext.Configuration.Token)&wsfunction=core_user_search_identity&moodlewsrestformat=json&query=%%"
        Method = 'GET'
    }

    $importedAccounts = Invoke-RestMethod @splatGetParams
    if ($importedAccounts.exception) {
        throw $importedAccounts.message
    }
    if ($importedAccounts -is [string] -and $importedAccounts -match '<html|<!DOCTYPE html') {
        throw "API returned an HTML page. This usually indicates that the Moodle URL is incorrect. Please verify the configuration."
    }

    foreach ($importedAccount in $importedAccounts.list) {
        
        # Flatten the extrafields into the importedAccount object for easier access
        foreach ($extraField in $importedAccount.extrafields) {
            $importedAccount | Add-Member -MemberType NoteProperty -Name $extraField.name -Value $extraField.value -Force
        }

        # Making sure only fieldMapping fields are imported
        $data = @{}
        foreach ($field in $actionContext.ImportFields) {
            $data[$field] = $importedAccount.$field
        }

        # Add the first and last name to the data object from the full name if they are included in the importFields.
        $nameArray = $importedAccount.FullName -split ' '
        if ($actionContext.ImportFields -contains "firstname") {
            $data['firstname'] = $nameArray | Select-Object -First 1
        }
        if ($actionContext.ImportFields -contains "lastname") {
            $data['lastname'] = $nameArray | Select-Object -Last 1
        }

        # Make sure the displayName has a value
        if ([string]::IsNullOrEmpty($importedAccount.FullName)) {
            $importedAccount.FullName = $importedAccount.Id
        }

        # Make sure the userName has a value
        if ([string]::IsNullOrWhiteSpace($importedAccount.UserName)) {
            $importedAccount.UserName = $importedAccount.Id
        }

        # Return the result
        Write-Output @{
            AccountReference = $importedAccount.Id
            DisplayName      = $importedAccount.FullName
            UserName         = $importedAccount.UserName
            Data             = $data
        }
    }
    Write-Information 'Moodle account entitlement import completed'
}
catch {
    $ex = $PSItem
    if ($($ex.Exception.GetType().FullName -eq 'Microsoft.PowerShell.Commands.HttpResponseException') -or
        $($ex.Exception.GetType().FullName -eq 'System.Net.WebException')) {
        $errorObj = Resolve-MoodleError -ErrorObject $ex
        Write-Warning "Error at Line '$($errorObj.ScriptLineNumber)': $($errorObj.Line). Error: $($errorObj.ErrorDetails)"
        Write-Error "Could not import Moodle account entitlements. Error: $($errorObj.FriendlyMessage)"
    }
    else {
        Write-Warning "Error at Line '$($ex.InvocationInfo.ScriptLineNumber)': $($ex.InvocationInfo.Line). Error: $($ex.Exception.Message)"
        Write-Error "Could not import Moodle account entitlements. Error: $($ex.Exception.Message)"
    }
}
