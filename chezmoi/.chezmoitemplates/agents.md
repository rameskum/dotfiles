<!-- Rendered by chezmoi from home/AGENTS.md in rameskum/dotfiles and ~/brain/INDEX.md. Edit those, not this file. -->
{{ include (joinPath .chezmoi.workingTree "home/AGENTS.md") | trim }}
{{- $index := joinPath .chezmoi.homeDir "brain/INDEX.md" }}
{{- if stat $index }}

{{ include $index | trim }}
{{- end }}
