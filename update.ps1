#################################################
# HelloID-Conn-Prov-Target-Moodle-Update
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
    # Verify if [accountReference] has a value
    if ([string]::IsNullOrEmpty($($actionContext.References.Account))) {
        throw 'The account reference could not be found'
    }

    Write-Information 'Verifying if a Moodle account exists'
    $splatGetParams = @{
        Uri    = "$($actionContext.Configuration.BaseUrl)/webservice/rest/server.php?wstoken=$($actionContext.Configuration.Token)&wsfunction=core_user_get_users_by_field&field=id&values[0]=$($actionContext.References.Account)&moodlewsrestformat=json"
        Method = 'GET'
    }
    $correlatedAccount = (Invoke-RestMethod @splatGetParams) | select-object -First 1
    if ($correlatedAccount.exception) {
        if ($correlatedAccount.exception -eq 'dml_missing_record_exception') {
            $correlatedAccount = $null
        } else {
            throw $correlatedAccount.message
        }
    }
    if ($correlatedAccount -is [string] -and $correlatedAccount -match '<html|<!DOCTYPE html') {
        throw "API returned an HTML page. This usually indicates that the Moodle URL is incorrect. Please verify the configuration."
    }

    if ($null -ne $correlatedAccount) {
        $outputContext.PreviousData = ($correlatedAccount | Select-Object $outputContext.Data.PSObject.Properties.Name) 

        # Always compare the account against the current account in target system
        $splatCompareProperties = @{
            ReferenceObject  = @($correlatedAccount.PSObject.Properties)
            DifferenceObject = @($actionContext.Data.PSObject.Properties)
        }

        $propertiesChanged = Compare-Object @splatCompareProperties -PassThru | Where-Object { $_.SideIndicator -eq '=>' }
        if ($propertiesChanged) {
            $lifecycleProcess = 'UpdateAccount'
        }
        else {
            $lifecycleProcess = 'NoChanges'
        }
    }
    else {
        $lifecycleProcess = 'NotFound'
    }

    # Process
    switch ($lifecycleProcess) {
        'UpdateAccount' {
            Write-Information "Account property(s) required to update: $($propertiesChanged.Name -join ', ')"

            $splatUpdateParams = @{
                Uri    = "$($actionContext.Configuration.BaseUrl)/webservice/rest/server.php?wstoken=$($actionContext.Configuration.Token)&wsfunction=core_user_update_users&moodlewsrestformat=json"
                Method = 'POST'
                Body   = "users[0][id]=$($actionContext.References.Account)&"+(($actionContext.Data | Select-Object $propertiesChanged.Name).PSObject.Properties.ForEach({"users[0][$($_.Name)]=$($_.Value)"}) -join "&")
                Headers = @{
                    'Content-Type' = 'application/x-www-form-urlencoded'
                }
            }

            if (-not($actionContext.DryRun -eq $true)) {
                Write-Information "Updating Moodle account with accountReference: [$($actionContext.References.Account)]"
                $updateResponse = Invoke-RestMethod @splatUpdateParams
                if ($updateResponse.exception) {
                    throw $updateResponse.message
                }
                if ($updateResponse.warnings) {
                    write-Warning "Moodle API returned warnings: $($updateResponse.warnings.message) The update may have been partially successful. Please verify the account in Moodle."
                }
                if ($updateResponse -is [string] -and $updateResponse -match '<html|<!DOCTYPE html') {
                    throw "API returned an HTML page. This usually indicates that the Moodle URL is incorrect. Please verify the configuration."
                }
            }
            else {
                Write-Information "[DryRun] Update Moodle account with accountReference: [$($actionContext.References.Account)], will be executed during enforcement"
            }

            $outputContext.Success = $true
            $outputContext.AuditLogs.Add([PSCustomObject]@{
                    Message = "Update account was successful, Account property(s) updated: [$($propertiesChanged.name -join ',')]"
                    IsError = $false
                })
            break
        }

        'NoChanges' {
            Write-Information "No changes to Moodle account with accountReference: [$($actionContext.References.Account)]"
            $outputContext.Success = $true
            $outputContext.AuditLogs.Add([PSCustomObject]@{
                    Message = "Skipped updating Moodle account with AccountReference: [$($actionContext.References.Account)]. Reason: No changes."
                    IsError = $false
                })
            break
        }

        'NotFound' {
            Write-Information "Moodle account: [$($actionContext.References.Account)] could not be found, indicating that it may have been deleted"
            $outputContext.Success = $false
            $outputContext.AuditLogs.Add([PSCustomObject]@{
                    Message = "Moodle account: [$($actionContext.References.Account)] could not be found, indicating that it may have been deleted"
                    IsError = $true
                })
            break
        }
    }
}
catch {
    $outputContext.Success = $false
    $ex = $PSItem
    if ($($ex.Exception.GetType().FullName -eq 'Microsoft.PowerShell.Commands.HttpResponseException') -or
        $($ex.Exception.GetType().FullName -eq 'System.Net.WebException')) {
        $errorObj = Resolve-MoodleError -ErrorObject $ex
        $auditLogMessage = "Could not update Moodle account: [$($actionContext.References.Account)]. Error: $($errorObj.FriendlyMessage)"
        Write-Warning "Error at Line '$($errorObj.ScriptLineNumber)': $($errorObj.Line). Error: $($errorObj.ErrorDetails)"
    }
    else {
        $auditLogMessage = "Could not update Moodle account: [$($actionContext.References.Account)]. Error: $($ex.Exception.Message)"
        Write-Warning "Error at Line '$($ex.InvocationInfo.ScriptLineNumber)': $($ex.InvocationInfo.Line). Error: $($ex.Exception.Message)"
    }
    $outputContext.AuditLogs.Add([PSCustomObject]@{
            Message = $auditLogMessage
            IsError = $true
        })
}
