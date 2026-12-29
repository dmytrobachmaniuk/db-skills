# Install-ClaudeKit (db-skills) — ставить у проєкт pstack (potato) і spec-kit (SDD),
# на вимогу — ponytail і особисті скіли з теки skills/.
# Підключається з $PROFILE; команда: Install-ClaudeKit або ckit.

# Теки й назви, спільні для зрізаного pstack.
$script:CKitForkRoot   = Join-Path $env:USERPROFILE '.claude\custom-plugins'
$script:CKitMarketName = 'sdd-pstack'
$script:CKitUpstream   = Join-Path $env:USERPROFILE '.claude\plugins\marketplaces\cursor-plugins\harness\pstack\claude-code'

# Скіли, які прибираються зі зрізаної збірки. Вони не видаляються з апстріму,
# лише не потрапляють у форк: кожен коштує токенів у КОЖНІЙ сесії, а ці не
# стосуються жодного з проєктів (Grok Bot + Tailscale).
$script:CKitDropSkills = @('make-bot-ui')

# Скіли, які ховаються з меню, але лишаються на диску: poteto-mode та інші
# скіли читають їх за шляхом, як принципи. За журналами сесій (листопад 2026)
# жоден із них не викликався й не читався. Повернути скіл у меню — прибрати зі списку.
# 07.12.2026 повернуто: architect, blast-radius, correct, no-comments, bro, poteto-help,
# in-your-own-words, unslop, show-me-your-work, reflect, swarm. create-verification-skill
# лишився схованим: його нішу (підняти застосунок і прогнати як користувач) у
# робочому проєкті закривають qa-storm і e2e.
$script:CKitHideSkills = @(
    'automate-me', 'benchmark-checklist', 'create-verification-skill', 'figure-it-out',
    'maintain-formal-verification-skill', 'maintain-verification-skill', 'recall',
    'sharpen', 'technical-writing', 'typescript-best-practices'
)

# Особисті скіли, що стосуються мене, а не проєкту (стиль комітів, PR, Miro; флоу фіксу бага):
# завжди йдуть у ~/.claude/skills, хоч би який -Scope.
$script:CKitUserSkills = @('done-styles', 'bug-fix')

# Сторонні скіли, що ставляться разом з особистими (-Only skills): репозиторій GitHub і тека скіла в ньому.
# security-audit — аудит безпеки від Cloudflare (MIT); звіт пише поза проєктом, у ~/security-audit-skill/.
$script:CKitExternalSkills = @(
    @{ Name = 'security-audit'; Repo = 'cloudflare/security-audit-skill'; Path = 'skills/security-audit' }
)

# Ponytail: апстрім — клон маркетплейсу DietrichGebert/ponytail.
$script:CKitPonytailUpstream = Join-Path $env:USERPROFILE '.claude\plugins\marketplaces\ponytail'
# Рекламний бенчмарк і довідка: у кожній сесії коштують токенів, користі мало.
$script:CKitPonytailDrop = @('ponytail-gain', 'ponytail-help')

<#
.SYNOPSIS
Додає або оновлює плагін у маніфесті локального маркетплейсу, не чіпаючи інших.
Маніфест спільний: у ньому, крім pstack, живуть ponytail та інші плагіни, і перезапис
цілим файлом викидав би їх.
#>
function Set-CKitMarketPlugin {
    param([string]$Name, [string]$Description)
    $file = Join-Path $script:CKitForkRoot '.claude-plugin\marketplace.json'
    New-Item -ItemType Directory -Force -Path (Split-Path $file) | Out-Null
    $plugins = @()
    if (Test-Path $file) {
        $plugins = @((Get-Content $file -Raw | ConvertFrom-Json).plugins | Where-Object { $_.name -ne $Name })
    }
    $plugins += [pscustomobject]@{ source = "./$Name"; name = $Name; description = $Description }
    [ordered]@{
        name    = $script:CKitMarketName
        owner   = @{ name = 'db-skills' }
        plugins = @($plugins | Sort-Object name)
    } | ConvertTo-Json -Depth 6 | Set-Content $file -Encoding utf8
}

<#
.SYNOPSIS
Збирає зрізану копію pstack і реєструє її як локальний маркетплейс.

.DESCRIPTION
Три зрізи, усі заради always-on вартості (назва й опис КОЖНОГО скіла
потрапляють у системний промпт кожної сесії, незалежно від того, чи ним
користуються; `disable-model-invocation` від цього не рятує):

1. 24 скіли `principle-*` переносяться зі `skills/` у `principles/`. Вони НЕ
   видаляються. Скіли pstack виконуються читанням файлу, а не інструментом
   Skill (див. docs/harness/claude-code.md), тож poteto-mode читає їх далі за
   новим шляхом. Втрачається лише можливість набрати /pstack:principle-* рукою.
2. Скіли з $CKitHideSkills ховаються в `hidden/` тим самим способом;
   перехресні посилання між skills/ і hidden/ переписуються.
3. Скіли з $CKitDropSkills видаляються разом із рядками, що на них посилаються.

Виміри — у README («Зріз pstack»).
#>
function Build-TrimmedPstack {
    [CmdletBinding()]
    param([switch]$DryRun)

    $fork = Join-Path $script:CKitForkRoot 'pstack'

    if (-not (Test-Path $script:CKitUpstream)) {
        throw "Апстрім pstack не знайдено: $script:CKitUpstream. Спершу: claude plugin marketplace add cursor/plugins"
    }
    if ($DryRun) {
        Write-Host "  [dry-run] зібрати зрізаний pstack у $fork" -ForegroundColor DarkYellow
        return
    }

    if (Test-Path $fork) { Remove-Item $fork -Recurse -Force }
    New-Item -ItemType Directory -Force -Path (Join-Path $script:CKitForkRoot '.claude-plugin') | Out-Null
    Copy-Item $script:CKitUpstream $fork -Recurse -Force

    $skills = Join-Path $fork 'skills'

    # 1. Принципи вбік, зі збереженням взаємних посилань (вони всі їдуть разом).
    $principles = Join-Path $fork 'principles'
    New-Item -ItemType Directory -Force -Path $principles | Out-Null
    $moved = @(Get-ChildItem $skills -Directory -Filter 'principle-*')
    $moved | ForEach-Object { Move-Item $_.FullName $principles -Force }

    # 1b. Приховані скіли — у hidden/ на тій самій глибині, тож їхні шляхи до docs/ не ламаються.
    $hiddenDir = Join-Path $fork 'hidden'
    New-Item -ItemType Directory -Force -Path $hiddenDir | Out-Null
    $hidden = @($script:CKitHideSkills | Where-Object { Test-Path (Join-Path $skills $_) })
    $hidden | ForEach-Object { Move-Item (Join-Path $skills $_) $hiddenDir -Force }
    $kept = @(Get-ChildItem $skills -Directory | ForEach-Object Name)
    # Перехресні посилання між skills/ і hidden/ переписуються з будь-якої глибини:
    # `../x/` → `../../hidden/x/`, а з references/ `../../x/` → `../../../hidden/x/`.
    function Repoint([string]$root, [string[]]$names, [string]$to) {
        if (-not $names) { return }
        $re = '(?<![\w./])((?:\.\./)+)(' + (($names | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')/'
        Get-ChildItem $root -Recurse -File -Include '*.md' | ForEach-Object {
            $text = Get-Content $_.FullName -Raw
            $fixed = [regex]::Replace($text, $re, "`${1}../$to/`$2/")
            if ($fixed -ne $text) { Set-Content $_.FullName $fixed -NoNewline -Encoding utf8 }
        }
    }
    Repoint $skills $hidden 'hidden'
    Repoint $hiddenDir $kept 'skills'

    # poteto-mode резолвить листки принципів за відносним шляхом — перенаправляємо.
    $pm = Join-Path $skills 'poteto-mode\SKILL.md'
    $old = 'Bundled skills live at `../<name>/SKILL.md` from this file, so put this file''s absolute path in every `poteto-agent` prompt.'
    $new = $old + ' The principle leaves are the exception in this install: they live at `../../principles/principle-<title>/SKILL.md`, outside `skills/`, and are reachable by path only. Read them there exactly as before. They are not registered skills here, so never tell the user to type `/pstack:principle-<title>`.'
    if ($hidden) {
        $new += ' These bundled skills are hidden the same way and live at `../../hidden/<name>/SKILL.md`: ' +
            (($hidden | ForEach-Object { "``$_``" }) -join ', ') + '. Read and use them exactly as before, but never tell the user to type `/pstack:<name>` for them.'
    }
    $body = Get-Content $pm -Raw
    # .Contains(), не -like: у шаблонах зворотна лапка екранує наступний символ,
    # а цей рядок їх містить, тож -like ніколи не збігається.
    if (-not $body.Contains($old)) { throw "poteto-mode/SKILL.md змінився в апстрімі: рядок про шляхи до скілів не знайдено. Перевір патч." }
    Set-Content $pm ($body.Replace($old, $new)) -NoNewline -Encoding utf8

    # 1c. Ресурси паралельних агентів (09.12.2026). arena і interrogate (він бере фази A/B
    # з arena) дають кожному кандидату свій worktree, а прибирати за ними ніхто не вчив:
    # за добу в одному проєкті лишалось 9 worktree (частина — у корені C:\, бо git без
    # core.longpaths), живі vite preview і приватні GOCACHE по 1–2,4 ГБ на агента
    # (~40 ГБ записів на SSD за добу). Деталі: D:\Personal Claude\fixes\01_чистота_Windows.md.
    $resources = @'


Resource rules go into every candidate's brief, because all candidates share one machine and one disk:

- Work only in the worktree or output path you were given. Never run `git worktree add` yourself, and never create folders at a drive root or outside the repository.
- Share caches. Do not set `GOCACHE`, `GOMODCACHE`, `npm_config_cache`, or a pnpm `store-dir`. The default caches are safe for parallel builds, and a private one rebuilds gigabytes from scratch for every candidate.
- Install dependencies only in the package the task touches, with `pnpm install --prefer-offline --frozen-lockfile`, so packages link from the shared store. Never copy `node_modules`.
- Before reporting, stop every process you started (dev servers, `vite preview`, `go run`, watchers) and delete what you wrote outside your worktree, such as binaries in `/tmp`. Name anything you could not stop.
'@
    $cleanup = @'
Clean up what the fan-out left before you reply, because worktrees, caches, and servers otherwise outlive the session:

1. Copy what the reply needs out of each candidate's worktree first. A repro goes into the reply as text. Save any other uncommitted diff with `git -C <worktree> diff --binary` as a patch in the session scratchpad.
2. Stop leftover processes whose command line points into a candidate's worktree.
3. For each candidate's worktree, run `git worktree unlock <path>` (ignore an error), then `git worktree remove --force <path>`. If the folder survives on "Filename too long", run `git config --global core.longpaths true` once, and on Windows delete it with `cmd /c rd /s /q "\\?\<absolute path>"`. Finish with `git worktree prune`.
4. Delete the `/tmp/arena-<slug>/` output folders and any cache or binary a candidate left in `/tmp`.

Put one line in the reply: what was removed, the patches saved, and anything kept and why.
'@
    $patches = @(
        @{ File = 'arena\SKILL.md'; Old = '(Frame, Fan out, Cross-judge, Pick, Graft, Verify)'; New = '(Frame, Fan out, Cross-judge, Pick, Graft, Verify, Clean up)' }
        @{ File = 'arena\SKILL.md'; Old = 'If a candidate produces no output, proceed with N-1 and note the dropout.'; New = 'If a candidate produces no output, proceed with N-1 and note the dropout.' + $resources.TrimEnd() }
        @{ File = 'arena\SKILL.md'; Old = '## Outputs'; New = "## Phase G: Clean up`n`n" + $cleanup.TrimEnd() + "`n`n## Outputs" }
        @{ File = 'interrogate\SKILL.md'; Old = '## Output'; New = "## Clean up`n`n" + $cleanup.TrimEnd() + "`n`n## Output" }
    )
    foreach ($p in $patches) {
        $f = Join-Path $skills $p.File
        $raw = Get-Content $f -Raw
        $nl = if ($raw.Contains("`r`n")) { "`r`n" } else { "`n" }
        $body = $raw -replace "`r`n", "`n"
        $i = $body.IndexOf($p.Old)
        if ($i -lt 0 -or $body.IndexOf($p.Old, $i + 1) -ge 0) { throw "$($p.File) змінився в апстрімі: якір «$($p.Old)» не знайдено або він не єдиний. Перевір патч ресурсів." }
        $body = $body.Substring(0, $i) + ($p.New -replace "`r`n", "`n") + $body.Substring($i + $p.Old.Length)
        Set-Content $f ($body -replace "`n", $nl) -NoNewline -Encoding utf8
    }

    # 2. Зайві скіли геть, разом із посиланнями на них.
    $dropped = @()
    foreach ($name in $script:CKitDropSkills) {
        $dir = Join-Path $skills $name
        if (-not (Test-Path $dir)) { continue }
        Remove-Item $dir -Recurse -Force
        $dropped += $name
        Get-ChildItem $fork -Recurse -File -Include '*.md' |
            Where-Object { (Get-Content $_.FullName -Raw) -match [regex]::Escape($name) } |
            ForEach-Object {
                $lines = Get-Content $_.FullName | Where-Object { $_ -notmatch [regex]::Escape($name) }
                Set-Content $_.FullName ($lines -join "`n") -Encoding utf8
            }
    }

    Set-CKitMarketPlugin 'pstack' ('pstack, зрізаний: принципи й рідко вживані скіли не зареєстровані (читаються з ../../principles/ і ../../hidden/), прибрано ' + ($script:CKitDropSkills -join ', '))

    [pscustomobject]@{
        Fork       = $fork
        Principles = $moved.Count
        Hidden     = $hidden.Count
        Dropped    = $dropped
        Skills     = (Get-ChildItem $skills -Directory).Count
    }
}

<#
.SYNOPSIS
Збирає зрізаний ponytail у тому ж локальному маркетплейсі й ставить йому типовий режим off.

.DESCRIPTION
Ponytail тримає хуки на старт сесії й кожне повідомлення; в режимі off вони
нічого не додають у контекст. Типовий off пишеться в його config.json, лише
якщо там ще не задано defaultMode: свій вибір користувача не перетирається.
#>
function Build-TrimmedPonytail {
    [CmdletBinding()]
    param([switch]$DryRun)

    $fork = Join-Path $script:CKitForkRoot 'ponytail'
    if (-not (Test-Path $script:CKitPonytailUpstream)) {
        throw "Апстрім ponytail не знайдено: $script:CKitPonytailUpstream. Спершу: claude plugin marketplace add DietrichGebert/ponytail"
    }
    if ($DryRun) {
        Write-Host "  [dry-run] зібрати зрізаний ponytail у $fork" -ForegroundColor DarkYellow
        return
    }

    if (Test-Path $fork) { Remove-Item $fork -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $fork | Out-Null
    Get-ChildItem $script:CKitPonytailUpstream -Force | Where-Object Name -ne '.git' |
        Copy-Item -Destination $fork -Recurse -Force
    $dropped = @($script:CKitPonytailDrop | Where-Object { Test-Path (Join-Path $fork "skills\$_") })
    $dropped | ForEach-Object { Remove-Item (Join-Path $fork "skills\$_") -Recurse -Force }

    Set-CKitMarketPlugin 'ponytail' ('ponytail, зрізаний: прибрано ' + ($script:CKitPonytailDrop -join ', ') + '; типовий режим off')

    # Та сама тека, що в hooks/ponytail-config.js на Windows.
    $cfgDir = if ($env:XDG_CONFIG_HOME) { Join-Path $env:XDG_CONFIG_HOME 'ponytail' } else { Join-Path $env:APPDATA 'ponytail' }
    $cfgFile = Join-Path $cfgDir 'config.json'
    $cfg = [pscustomobject]@{}
    if (Test-Path $cfgFile) { $cfg = Get-Content $cfgFile -Raw | ConvertFrom-Json }
    $mode = $cfg.defaultMode
    if (-not $mode) {
        New-Item -ItemType Directory -Force -Path $cfgDir | Out-Null
        $cfg | Add-Member -NotePropertyName defaultMode -NotePropertyValue 'off' -Force
        $cfg | ConvertTo-Json -Depth 6 | Set-Content $cfgFile -Encoding utf8
        $mode = 'off'
    }

    [pscustomobject]@{
        Fork        = $fork
        Dropped     = $dropped
        Skills      = (Get-ChildItem (Join-Path $fork 'skills') -Directory).Count
        DefaultMode = $mode
    }
}

<#
.SYNOPSIS
Ставить особисті скіли з теки skills/ цього репозиторію, як spec-kit ставить свої:
у проєкт (.claude/skills/<назва>), а зі -Scope user — у ~/.claude/skills.
Скіли без стану: усе проєктне (профіль, реєстри знахідок) кожен скіл тримає в
теці проєкту (.owasp/, .qa-storm/, .pr-verdict/), яку створює своєю командою init. Тому копія
скіла перезаписується цілком, а стару копію (файли, яких більше немає в репо) прибирає.
Адаптери несуть дані одного проєкту — реєстри відкритих вад, адреси, шляхи цієї
машини — тож живуть поза git, у private/adapters/<скіл>/<назва>/ (тека private/ у
.gitignore), і копіюються лише ті, чий рядок `detect:` у profile.md збігається з цим
репозиторієм; зі -Scope user — жоден. Так само поза git лежать особисті скіли одного
автора: private/skills/<назва>/ ставиться нарівні зі skills/. Адаптер можна покласти
і в skills/<скіл>/adapters/<назва>/, якщо його дані не таємні.
Теки даних скілів і їхніх робочих копій коду (.claude/worktrees/) потрапляють у
.git/info/exclude за будь-якого скоупу; самі скіли — лише за local.
#>
function Install-CKitSkills {
    param([string]$Target, [string]$Scope = 'local', [switch]$DryRun)
    $roots = @((Join-Path $PSScriptRoot 'skills'), (Join-Path $PSScriptRoot 'private\skills')) | Where-Object { Test-Path $_ }
    $dst = if ($Scope -eq 'user') { Join-Path $env:USERPROFILE '.claude\skills' } else { Join-Path $Target '.claude\skills' }
    $done = @(); $adapters = @(); $personal = @()
    foreach ($skill in $roots | ForEach-Object { Get-ChildItem $_ -Directory } | Sort-Object Name) {
        $isUser = $skill.Name -in $script:CKitUserSkills
        $to = if ($isUser) { Join-Path $env:USERPROFILE ".claude\skills\$($skill.Name)" } else { Join-Path $dst $skill.Name }
        $fit = @()
        $adapterRoots = @((Join-Path $skill.FullName 'adapters'), (Join-Path $PSScriptRoot "private\adapters\$($skill.Name)"))
        foreach ($a in $adapterRoots | ForEach-Object { Get-ChildItem $_ -Directory -ErrorAction SilentlyContinue }) {
            $line = Select-String -Path (Join-Path $a.FullName 'profile.md') -Pattern '^detect:\s*(.+)$' -ErrorAction SilentlyContinue |
                Select-Object -First 1
            $files = if ($line) { $line.Matches[0].Groups[1].Value -split '\s*,\s*' | Where-Object { $_ } } else { @() }
            if ($Scope -ne 'user' -and $files -and -not ($files | Where-Object { -not (Test-Path (Join-Path $Target $_)) })) {
                $fit += $a
            }
        }
        if (-not $DryRun) {
            if (Test-Path $to) { Remove-Item $to -Recurse -Force }
            New-Item -ItemType Directory -Force $to | Out-Null
            Get-ChildItem $skill.FullName -Force | Where-Object Name -ne 'adapters' | Copy-Item -Destination $to -Recurse -Force
            foreach ($a in $fit) {
                New-Item -ItemType Directory -Force (Join-Path $to 'adapters') | Out-Null
                Copy-Item $a.FullName (Join-Path $to 'adapters') -Recurse -Force
            }
        }
        if ($isUser) { $personal += $skill.Name; continue }
        $done += $skill.Name
        $adapters += $fit | ForEach-Object { "$($skill.Name)/$($_.Name)" }
    }
    # Сторонні скіли: клон апстріму в custom-plugins/_upstream (оновлюється щоразу), копія скіла — туди ж, куди й свої.
    foreach ($ext in $script:CKitExternalSkills) {
        $clone = Join-Path $script:CKitForkRoot "_upstream\$($ext.Repo -replace '^.*/', '')"
        if ($DryRun) { $done += $ext.Name; continue }
        if (Test-Path (Join-Path $clone '.git')) { git -C $clone pull -q --ff-only 2>&1 | Out-Null }
        else { git clone -q --depth 1 "https://github.com/$($ext.Repo).git" $clone 2>&1 | Out-Null }
        $from = Join-Path $clone $ext.Path
        if (-not (Test-Path (Join-Path $from 'SKILL.md'))) { Write-Host "  ✗ $($ext.Name): немає $($ext.Path)/SKILL.md в $($ext.Repo)" -ForegroundColor Red; continue }
        $to = Join-Path $dst $ext.Name
        if (Test-Path $to) { Remove-Item $to -Recurse -Force }
        New-Item -ItemType Directory -Force $to | Out-Null
        Copy-Item (Join-Path $from '*') $to -Recurse -Force
        $done += $ext.Name
    }
    if ($Scope -ne 'user' -and -not $DryRun) {
        $exclude = Join-Path $Target '.git\info\exclude'
        if (Test-Path (Split-Path $exclude)) {
            $have = if (Test-Path $exclude) { Get-Content $exclude } else { @() }
            $want = @('.owasp/', '.qa-storm/', '.pr-verdict/', '.claude/worktrees/')
            if ($Scope -eq 'local') { $want += $done | ForEach-Object { ".claude/skills/$_/" } }
            $add = $want | Where-Object { $_ -notin $have }
            if ($add) { Add-Content $exclude $add }
        }
    }
    # Одна назва в двох місцях = два однакові скіли в меню: попередити про копію рівня користувача.
    if ($Scope -ne 'user') {
        $dupes = $done | Where-Object { Test-Path (Join-Path $env:USERPROFILE ".claude\skills\$_") }
        if ($dupes) { Write-Host "  ! є і в ~/.claude/skills: $($dupes -join ', ') — прибери ту копію, щоб скіл не двоївся" -ForegroundColor Yellow }
    }
    [pscustomobject]@{ Names = $done; Dest = $dst; Adapters = $adapters; Personal = $personal }
}

<#
.SYNOPSIS
Перебудовує каталог скілів (catalog/skills.json) з того, що зараз установлено, і кладе
агенту правило ~/.claude/rules/skill-finder.md: як шукати скіл під задачу командою skills.
#>
function Update-CKitCatalog {
    param([switch]$DryRun)
    if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Write-Host '  ✗ node не знайдено — каталог не зібрано' -ForegroundColor Red; return }
    if ($DryRun) { Write-Host '  [dry-run] node catalog/build.mjs; правило skill-finder.md' -ForegroundColor DarkYellow; return }
    node (Join-Path $PSScriptRoot 'catalog\build.mjs')
    $cli = (Join-Path $PSScriptRoot 'catalog\skills.mjs') -replace '\\', '/'
    $rule = Join-Path $env:USERPROFILE '.claude\rules\skill-finder.md'
    New-Item -ItemType Directory -Force (Split-Path $rule) | Out-Null
    @(
        '# Каталог скілів (db-skills; генерує ckit -Only catalog)'
        ''
        "Не знаєш, який скіл узяти під задачу, або користувач питає «який скіл для …» — спитай каталог: ``node `"$cli`" <задача словами>`` (``--json`` — для розбору, ``show <назва>`` — повна картка зі шляхом до SKILL.md). Каталог знає і сховані скіли та принципи pstack, яких немає в меню: такий виконуєш, прочитавши його SKILL.md за шляхом із ``show``."
    ) | Set-Content $rule -Encoding utf8

    # Команда skills для інших оболонок: ~/.local/bin є в PATH і Windows (cmd), і Git Bash / zsh.
    $bin = Join-Path $env:USERPROFILE '.local\bin'
    New-Item -ItemType Directory -Force $bin | Out-Null
    $win = Join-Path $PSScriptRoot 'catalog\skills.mjs'
    Set-Content (Join-Path $bin 'skills.cmd') "@node `"$win`" %*" -Encoding ascii
    $posix = '/' + $cli.Substring(0, 1).ToLower() + $cli.Substring(2)   # D:/x -> /d/x
    [IO.File]::WriteAllText((Join-Path $bin 'skills'), "#!/bin/sh`nexec node `"$posix`" `"`$@`"`n")
}

# Команда для терміналу: skills <задача> / skills show <назва> / skills
function skills { node (Join-Path $PSScriptRoot 'catalog\skills.mjs') @args }

function Install-ClaudeKit {
    [CmdletBinding()]
    param(
        # Тека проєкту; якщо всередині git-репо — береться його корінь.
        [string]$Path = (Get-Location).Path,
        # Скоуп pstack: local — лише ти й лише цей проєкт; project — у .claude/settings.json для всієї команди; user — усі твої проєкти.
        [ValidateSet('local', 'project', 'user')]
        [string]$Scope = 'local',
        # Скрипти spec-kit: auto бере те, що вже стоїть у проєкті, інакше sh, якщо є bash, інакше ps.
        [ValidateSet('auto', 'sh', 'ps', 'py')]
        [string]$Script = 'auto',
        # all = pstack + spec-kit; ponytail ставиться лише явно (-Only ponytail): у нього хуки на кожне повідомлення.
        # skills — особисті скіли з теки skills/ у .claude/skills проєкту (або ~/.claude/skills при -Scope user); лише явно.
        # catalog — лише перебудувати каталог скілів; після будь-якого кроку він перебудовується сам.
        [ValidateSet('all', 'pstack', 'speckit', 'ponytail', 'skills', 'catalog')]
        [string]$Only = 'all',
        # Ставити pstack як є, без зрізу (див. Build-TrimmedPstack).
        [switch]$FullPstack,
        # Переініціалізувати spec-kit, навіть якщо .specify/ уже є.
        [switch]$Force,
        # Лише показати, що буде зроблено.
        [switch]$DryRun
    )

    $ErrorActionPreference = 'Stop'
    function Say([string]$m, [string]$c = 'Gray') { Write-Host $m -ForegroundColor $c }
    function Run([string]$label, [scriptblock]$sb) {
        if ($DryRun) { Say "  [dry-run] $label" 'DarkYellow'; return }
        Say "  → $label" 'Cyan'
        & $sb
        if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw "${label}: exit $LASTEXITCODE" }
    }

    # --- куди ставимо ---
    $target = (Resolve-Path $Path).Path
    $gitRoot = $null
    Push-Location $target
    try { $gitRoot = (git rev-parse --show-toplevel 2>$null) } catch {}
    Pop-Location
    if ($gitRoot) {
        $target = (Resolve-Path $gitRoot).Path
    } else {
        Say "! $target — не git-репозиторій. Ставлю сюди, але закомітити результат не вийде." 'Yellow'
    }
    Say "Проєкт: $target" 'Green'

    # --- що є в системі ---
    $hasClaude  = [bool](Get-Command claude  -ErrorAction SilentlyContinue)
    $hasSpecify = [bool](Get-Command specify -ErrorAction SilentlyContinue)
    $hasBash    = [bool](Get-Command bash    -ErrorAction SilentlyContinue)

    $doPstack  = $Only -in 'all', 'pstack'
    $doSpeckit = $Only -in 'all', 'speckit'
    $doPonytail = $Only -eq 'ponytail'
    $doSkills  = $Only -eq 'skills'
    $summary = [ordered]@{}

    if ($doSkills) {
        Say "`n[skills]" 'White'
        $r = Install-CKitSkills -Target $target -Scope $Scope -DryRun:$DryRun
        Say "  → $($r.Dest): $($r.Names -join ', ')" 'Cyan'
        $ad = if ($r.Adapters) { $r.Adapters -join ', ' } else { 'жодного — init зніме профіль з коду' }
        Say "    адаптери: $ad" 'Gray'
        if ($r.Personal) { Say "  → ~/.claude/skills (особисті, для всіх проєктів): $($r.Personal -join ', ')" 'Cyan' }
        $summary.skills = "$($r.Names -join ', ') ($Scope)"
    }

    Push-Location $target
    try {
        # ================= pstack =================
        if ($doPstack) {
            Say "`n[pstack]" 'White'
            if (-not $hasClaude) {
                Say "  ✗ claude не знайдено в PATH — пропускаю." 'Red'
                $summary.pstack = 'пропущено: нема claude'
            } else {
                $wantMarket = if ($FullPstack) { 'cursor-plugins' } else { $script:CKitMarketName }
                $installed = @(claude plugin list --json 2>$null | ConvertFrom-Json) |
                    Where-Object { $_.id -eq "pstack@$wantMarket" }
                $here = $installed | Where-Object {
                    $_.scope -eq 'user' -or
                    ($_.projectPath -and (Resolve-Path $_.projectPath -ErrorAction SilentlyContinue).Path -eq $target)
                } | Select-Object -First 1

                if ($here -and -not $Force) {
                    Say "  ✓ уже стоїть (scope $($here.scope), v$($here.version), $wantMarket)" 'Green'
                    $summary.pstack = "уже був (v$($here.version), $($here.scope))"
                } elseif ($FullPstack) {
                    # --marketplace додає cursor/plugins, якщо його ще нема
                    Run "claude plugin install pstack --marketplace cursor/plugins --scope $Scope" {
                        claude plugin install pstack --marketplace cursor/plugins --scope $Scope
                    }
                    $summary.pstack = "встановлено, повний ($Scope)"
                } else {
                    # Апстрім потрібен як джерело копії, навіть якщо ставимо форк.
                    $markets = @(claude plugin marketplace list --json 2>$null | ConvertFrom-Json)
                    if (-not ($markets | Where-Object { $_.name -eq 'cursor-plugins' })) {
                        Run "claude plugin marketplace add cursor/plugins" {
                            claude plugin marketplace add cursor/plugins --scope $Scope
                        }
                    } else {
                        Run "claude plugin marketplace update cursor-plugins" {
                            claude plugin marketplace update cursor-plugins
                        }
                    }

                    Say "  → зрізаю pstack" 'Cyan'
                    $trim = Build-TrimmedPstack -DryRun:$DryRun
                    if ($trim) {
                        Say ("    принципів убік: {0}; сховано: {1}; прибрано: {2}; лишилось скілів: {3}" -f `
                            $trim.Principles, $trim.Hidden, ($trim.Dropped -join ', '), $trim.Skills) 'Gray'
                    }

                    if (-not ($markets | Where-Object { $_.name -eq $script:CKitMarketName })) {
                        Run "claude plugin marketplace add $script:CKitForkRoot" {
                            claude plugin marketplace add $script:CKitForkRoot --scope $Scope
                        }
                    } else {
                        Run "claude plugin marketplace update $script:CKitMarketName" {
                            claude plugin marketplace update $script:CKitMarketName
                        }
                    }

                    # Повний і зрізаний мають однакову назву плагіна — разом не стоять.
                    if (-not $DryRun) {
                        claude plugin uninstall "pstack@cursor-plugins" --scope $Scope 2>&1 | Out-Null
                        if ($Force) { claude plugin uninstall "pstack@$script:CKitMarketName" --scope $Scope 2>&1 | Out-Null }
                    }
                    Run "claude plugin install pstack@$script:CKitMarketName --scope $Scope" {
                        claude plugin install "pstack@$script:CKitMarketName" --scope $Scope
                    }
                    $summary.pstack = "встановлено, зрізаний ($Scope)"
                }
            }
        }

        # ================= ponytail =================
        if ($doPonytail) {
            Say "`n[ponytail]" 'White'
            if (-not $hasClaude) {
                Say "  ✗ claude не знайдено в PATH — пропускаю." 'Red'
                $summary.ponytail = 'пропущено: нема claude'
            } else {
                $markets = @(claude plugin marketplace list --json 2>$null | ConvertFrom-Json)
                if (-not ($markets | Where-Object { $_.name -eq 'ponytail' })) {
                    Run "claude plugin marketplace add DietrichGebert/ponytail" {
                        claude plugin marketplace add DietrichGebert/ponytail --scope $Scope
                    }
                } else {
                    Run "claude plugin marketplace update ponytail" { claude plugin marketplace update ponytail }
                }

                Say "  → зрізаю ponytail" 'Cyan'
                $trim = Build-TrimmedPonytail -DryRun:$DryRun
                if ($trim) {
                    Say ("    прибрано: {0}; лишилось скілів: {1}; типовий режим: {2}" -f `
                        ($trim.Dropped -join ', '), $trim.Skills, $trim.DefaultMode) 'Gray'
                }

                if (-not ($markets | Where-Object { $_.name -eq $script:CKitMarketName })) {
                    Run "claude plugin marketplace add $script:CKitForkRoot" {
                        claude plugin marketplace add $script:CKitForkRoot --scope $Scope
                    }
                } else {
                    Run "claude plugin marketplace update $script:CKitMarketName" {
                        claude plugin marketplace update $script:CKitMarketName
                    }
                }

                # Апстрімний і зрізаний мають однакову назву плагіна — разом не стоять.
                if (-not $DryRun) {
                    foreach ($sc in 'user', 'project', 'local') {
                        claude plugin uninstall 'ponytail@ponytail' --scope $sc 2>&1 | Out-Null
                    }
                    claude plugin uninstall "ponytail@$script:CKitMarketName" --scope $Scope 2>&1 | Out-Null
                }
                Run "claude plugin install ponytail@$script:CKitMarketName --scope $Scope" {
                    claude plugin install "ponytail@$script:CKitMarketName" --scope $Scope
                }
                $summary.ponytail = "встановлено, зрізаний ($Scope)"
            }
        }

        # ================= spec-kit =================
        if ($doSpeckit) {
            Say "`n[spec-kit]" 'White'
            $opts = Join-Path $target '.specify/init-options.json'
            $exists = Test-Path $opts

            if (-not $hasSpecify) {
                Say "  ✗ specify не знайдено. Постав CLI і повтори:" 'Red'
                Say "    uv tool install specify-cli --from git+https://github.com/github/spec-kit.git" 'Gray'
                $summary.speckit = 'пропущено: нема specify'
            } elseif ($exists -and -not $Force) {
                $cur = Get-Content $opts -Raw | ConvertFrom-Json
                Say "  ✓ уже ініціалізовано (v$($cur.speckit_version), script $($cur.script)). -Force — переініціалізувати." 'Green'
                $summary.speckit = "уже був (v$($cur.speckit_version))"
            } else {
                if ($Script -eq 'auto') {
                    if ($exists) { $Script = (Get-Content $opts -Raw | ConvertFrom-Json).script }
                    elseif ($hasBash) { $Script = 'sh' }
                    else { $Script = 'ps' }
                }

                # specify --force перезаписує свої шаблони; власні файли проєкту бережемо копією
                $guard = @('CLAUDE.md', '.claude/CLAUDE.md', '.specify/memory/constitution.md') |
                    ForEach-Object { Join-Path $target $_ } | Where-Object { Test-Path $_ }
                $backup = @{}
                foreach ($f in $guard) { $backup[$f] = Get-Content $f -Raw }

                Run "specify init --here --force --non-interactive --integration claude --script $Script" {
                    specify init --here --force --non-interactive --integration claude --script $Script
                }

                if (-not $DryRun) {
                    foreach ($f in $backup.Keys) {
                        if ((Get-Content $f -Raw) -ne $backup[$f]) {
                            Copy-Item $f "$f.speckit-new" -Force
                            Set-Content $f $backup[$f] -NoNewline
                            Say "  ↺ $f повернуто як було; версія spec-kit лежить у $f.speckit-new" 'Yellow'
                        }
                    }
                }
                $summary.speckit = "ініціалізовано (script $Script)"
            }
        }
    } finally {
        Pop-Location
    }

    # --- каталог скілів: після будь-якої зміни встановленого ---
    Say "`n[catalog]" 'White'
    Update-CKitCatalog -DryRun:$DryRun
    $summary.catalog = 'перебудовано; пошук: skills <задача>'

    # --- підсумок ---
    Say "`nПідсумок" 'White'
    foreach ($k in $summary.Keys) { Say ("  {0,-8} {1}" -f $k, $summary[$k]) }
    Say "`nДалі, у новій сесії Claude в цьому проєкті:" 'White'
    if ($doPstack)  { Say '  /setup-pstack            — моделі під ролі' }
    if ($doSpeckit) { Say '  /speckit-constitution    — принципи саме цього проєкту' }
    if ($doPonytail) { Say '  /ponytail lite|full|ultra — увімкнути на сесію; /ponytail band off — сховати панель' }
    if ($doSkills)  { Say '  /owasp init, /qa-storm init, /pr-verdict init — профіль цього проєкту (.owasp/, .qa-storm/, .pr-verdict/); далі /owasp, /qa-storm start, /pr-verdict <PR>' }
    if ($gitRoot -and $doSpeckit) { Say '  закомітити .specify/ і .claude/skills/speckit-*' }
    Say '  skills <задача> — який скіл узяти (у терміналі; агент знає про це з ~/.claude/rules/skill-finder.md)'
}

Set-Alias ckit Install-ClaudeKit
