#################################################
# HelloID-Conn-Prov-Target-Moodle-Create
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
    # Initial Assignments
    $outputContext.AccountReference = 'Currently not available'

    # Validate correlation configuration
    if ($actionContext.CorrelationConfiguration.Enabled) {
        $correlationField = $actionContext.CorrelationConfiguration.AccountField
        $correlationValue = $actionContext.CorrelationConfiguration.PersonFieldValue

        if ([string]::IsNullOrEmpty($($correlationField))) {
            throw 'Correlation is enabled but not configured correctly'
        }
        if ([string]::IsNullOrEmpty($($correlationValue))) {
            throw 'Correlation is enabled but [accountFieldValue] is empty. Please make sure it is correctly mapped'
        }

        # Determine if a user needs to be [created] or [correlated]
        Write-Information "Verifying if a Moodle account exists where $correlationField is: [$correlationValue]"

        $splatGetParams = @{
            Uri    = "$($actionContext.Configuration.BaseUrl)/webservice/rest/server.php?wstoken=$($actionContext.Configuration.Token)&wsfunction=core_user_get_users_by_field&field=$($correlationField)&values[0]=$($correlationValue)&moodlewsrestformat=json"
            Method = 'GET'
        }
        $correlatedAccount = Invoke-RestMethod @splatGetParams
        if ($correlatedAccount.exception) {
            throw $correlatedAccount.message
        }
        if ($correlatedAccount -is [string] -and $correlatedAccount -match '<html|<!DOCTYPE html') {
            throw "API returned an HTML page. This usually indicates that the Moodle URL is incorrect. Please verify the configuration."
        }
    }

    if ($correlatedAccount.Count -eq 0) {
        $lifecycleProcess = 'CreateAccount'
    }
    elseif ($correlatedAccount.Count -eq 1) {
        $lifecycleProcess = 'CorrelateAccount'
        $correlatedAccount = $correlatedAccount | Select-Object -First 1
    }
    elseif ($correlatedAccount.Count -gt 1) {
        throw "Multiple accounts found for person where $correlationField is: [$correlationValue]"
    }

    # Process
    switch ($lifecycleProcess) {
        'CreateAccount' {
            $splatCreateParams = @{
                Uri     = "$($actionContext.Configuration.BaseUrl)/webservice/rest/server.php?wstoken=$($actionContext.Configuration.Token)&wsfunction=core_user_create_users&moodlewsrestformat=json"
                Method  = 'POST'
                Body    = ($actionContext.Data.PSObject.Properties.ForEach({ "users[0][$($_.Name)]=$($_.Value)" }) -join "&")
                Headers = @{
                    'Content-Type' = 'application/x-www-form-urlencoded'
                }
            }

            # Make sure to test with special characters and if needed; add utf8 encoding.
            if (-not($actionContext.DryRun -eq $true)) {
                Write-Information 'Creating and correlating Moodle account'

                $createdAccount = (Invoke-RestMethod @splatCreateParams) | Select-Object -First 1
                if ($createdAccount.exception) {
                    throw $createdAccount.message
                }
                if ($createdAccount.warnings) {
                    write-Warning "Moodle API returned warnings: $($createdAccount.warnings.message) The createptunes may have been partially successful. Please verify the account in Moodle."
                }
                if ($createdAccount -is [string] -and $createdAccount -match '<html|<!DOCTYPE html') {
                    throw "API returned an HTML page. This usually indicates that the Moodle URL is incorrect. Please verify the configuration."
                }

                if ($outputContext.Data -contains "id") {
                    $outputContext.Data | Add-Member -MemberType NoteProperty -Name "id" -Value $createdAccount.id
                }
                $outputContext.AccountReference = $createdAccount.id
            }
            else {
                Write-Information '[DryRun] Create and correlate Moodle account, will be executed during enforcement'
            }
            $auditLogMessage = "Create account was successful. AccountReference is: [$($outputContext.AccountReference)]"
            break
        }

        'CorrelateAccount' {
            Write-Information 'Correlating Moodle account'

            $outputContext.Data = ($correlatedAccount | Select-Object $outputContext.Data.PSObject.Properties.Name)
            $outputContext.AccountReference = $correlatedAccount.Id
            $outputContext.AccountCorrelated = $true
            $auditLogMessage = "Correlated account: [$($outputContext.AccountReference)] on field: [$($correlationField)] with value: [$($correlationValue)]"
            break
        }
    }

    $outputContext.success = $true
    $outputContext.AuditLogs.Add([PSCustomObject]@{
            Action  = $lifecycleProcess
            Message = $auditLogMessage
            IsError = $false
        })
}
catch {
    $outputContext.success = $false
    $ex = $PSItem
    if ($($ex.Exception.GetType().FullName -eq 'Microsoft.PowerShell.Commands.HttpResponseException') -or
        $($ex.Exception.GetType().FullName -eq 'System.Net.WebException')) {
        $errorObj = Resolve-MoodleError -ErrorObject $ex
        $auditLogMessage = "Could not create or correlate Moodle account: [$($actionContext.References.Account)]. Error: $($errorObj.FriendlyMessage)"
        Write-Warning "Error at Line '$($errorObj.ScriptLineNumber)': $($errorObj.Line). Error: $($errorObj.ErrorDetails)"
    }
    else {
        $auditLogMessage = "Could not create or correlate Moodle account: [$($actionContext.References.Account)]. Error: $($ex.Exception.Message)"
        Write-Warning "Error at Line '$($ex.InvocationInfo.ScriptLineNumber)': $($ex.InvocationInfo.Line). Error: $($ex.Exception.Message)"
    }
    $outputContext.AuditLogs.Add([PSCustomObject]@{
            Message = $auditLogMessage
            IsError = $true
        })
}