# Stage 3 — AD DS Promotion

Goal: install the AD DS role and promote the server to a new forest.

## 1. Install the AD DS role

Server Manager → Manage → Add Roles and Features → Server Roles → tick
**Active Directory Domain Services** → accept the required features prompt
→ Install.

Or via PowerShell:

```powershell
Install-WindowsFeature -Name AD-Domain-Services -IncludeManagementTools
```

Confirm it installed:

```powershell
Get-WindowsFeature -Name AD-Domain-Services
# Install State should read "Installed"
```

## 2. Promote to a new forest

Launch the AD DS Configuration Wizard (notification flag in Server Manager,
or `Install-ADDSForest` in PowerShell).

| Setting | Value |
|---|---|
| Deployment operation | Add a new forest |
| Root domain name | `lab.local` |
| Forest/Domain functional level | Default (highest available) |
| DNS server | Enabled (default) |
| DSRM password | Set and stored securely — separate from any domain account, only needed for Directory Services Restore Mode |
| NetBIOS name | Auto-populated (`LAB`) |

DNS delegation warning during the wizard is expected and safe to ignore —
this domain isn't registered anywhere public.

The server reboots automatically on completion. Post-reboot, login is via
the domain account (`LAB\Administrator`) rather than the local one.

## 3. Point DNS at itself

Once AD DS/DNS is installed, update the NIC's DNS settings:

```
Preferred DNS: 127.0.0.1 (or 10.10.10.10)
```

Verify:

```powershell
nslookup lab.local
# should resolve to 10.10.10.10
```

## 4. Health check

```powershell
Get-ADDomain
dcdiag
```

### Note on `dcdiag` output

A fresh Server 2022 eval install is prone to a cosmetic bug where every
"passed test X" message fails to render, instead printing:

```
EvtFormatMessage failed, error 15033 The locale specific resource for the desired message is not present..
Resource ID 0x... not found.
Unable to print Resource ID 0x... .
```

This is a missing MUI (language resource) file affecting only the *text
formatting* of results — not the underlying tests. Look past the noise for
the actual substance, which for a healthy DC should include:

- DC advertising itself as DS/LDAP/GC/KDC/time server
- All expected SPNs found (LDAP, HOST, GC entries)
- `Verified share \\<hostname>\netlogon` and `...\sysvol`
- No errors across ForestDnsZones, DomainDnsZones, Schema, Configuration,
  Domain naming contexts
- RID pool available, DsBind successful
- All FSMO roles (Schema, Domain, PDC, RID, Infrastructure) held correctly
- "Found no KCC errors" in the replication topology check
- Core services (NTDS, DFSR, KDC, NETLOGON, w32time, DnsCache, etc.) all
  checked without failure

If all of the above is present with no genuine `failed test` lines, the DC
is healthy despite the noisy output.

## Next steps (not yet done)

- Configure DNS forwarders so the DC can resolve public internet names, not
  just `lab.local`
- Build out an OU structure and test user accounts
- Join a second VM to the domain to prove client-side authentication works
  end-to-end
- Start practicing GPOs
