<#
.SYNOPSIS
    Bulk-creates Active Directory users from a CSV file.

.DESCRIPTION
    For each row in the CSV, creates the user in the matching department OU,
    forces a password change at first logon, and adds the user to the
    department security group (GG_<Group>). Existing users are skipped.

    CSV columns: FirstName, LastName, Password, OU, Group
    Lab use only: initial passwords are read from the CSV in plaintext.
#>

$users = Import-Csv ".\users.example.csv"

foreach ($user in $users) {
    $username = "$($user.FirstName).$($user.LastName)"

    if (Get-ADUser -Filter "SamAccountName -eq '$username'" -ErrorAction SilentlyContinue) {
        Write-Warning "$username already exists, skipping"
        continue
    }

    $password = ConvertTo-SecureString $user.Password -AsPlainText -Force

    New-ADUser `
        -Name "$($user.FirstName) $($user.LastName)" `
        -GivenName $user.FirstName `
        -Surname $user.LastName `
        -SamAccountName $username `
        -UserPrincipalName "$username@homelab.local" `
        -AccountPassword $password `
        -ChangePasswordAtLogon $true `
        -Enabled $true `
        -Path "OU=$($user.OU),OU=Users,OU=TechSolutions,DC=homelab,DC=local"

    Add-ADGroupMember -Identity "GG_$($user.Group)" -Members $username
    Write-Host "Created $username"
}