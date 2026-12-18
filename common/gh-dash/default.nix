_:

{
  # v4.25+ reads the global config from XDG config, not ~/.gh-dash.yml.
  xdg.configFile."gh-dash/config.yml".text = ''
    # Needed by {{.RepoPath}} (lazygit binding) and the checkout action.
    repoPaths:
      svnlto/*: ~/projects/private/*
      svnlto/nix-config: ~/.config/nix
    prSections:
      - title: Mine
        filters: is:open author:@me sort:updated-desc
      - title: Review
        filters: -author:@me is:open review-requested:@me sort:updated-desc
      - title: All
        filters: is:open sort:updated-desc
    issuesSections:
      - title: My Issues
        filters: author:@me is:open sort:updated-desc
      - title: Assigned
        filters: assignee:@me is:open sort:updated-desc
      - title: All Issues
        filters: is:open sort:updated-desc

    defaults:
      refetchIntervalMinutes: 5
      preview:
        width: 84

    # ANSI indices, so the terminal theme supplies light/dark shades.
    theme:
      colors:
        text:
          primary: "7"
          secondary: "15"
          inverted: "0"
          faint: "8"
          warning: "3"
          success: "2"
        background:
          selected: "0"
        border:
          primary: "4"
          secondary: "0"
          faint: "8"

    keybindings:
      universal:
        - key: g
          name: lazygit
          command: >
            cd {{.RepoPath}} && lazygit
      prs:
        - key: c
          builtin: checkout
        - key: O
          name: open in browser
          command: >
            gh pr view {{.PrNumber}} --repo {{.RepoName}} --web
        - key: C
          name: create pr
          command: >
            gh pr create --repo {{.RepoName}} --web
      issues:
        - key: O
          name: open in browser
          command: >
            gh issue view {{.IssueNumber}} --repo {{.RepoName}} --web
        - key: C
          name: create issue
          command: >
            gh issue create --repo {{.RepoName}} --web
  '';
}
