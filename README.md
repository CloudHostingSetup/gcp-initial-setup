# CloudHostingSetup.com: Connect your Google Cloud project

Click the button below to give CloudHostingSetup.com access to build your
website server in your own Google Cloud project. A step-by-step guide opens
on the right side of the screen.

[![Open in Cloud Shell](https://gstatic.com/cloudssh/images/open-btn.svg)](https://shell.cloud.google.com/cloudshell/editor?cloudshell_git_repo=https%3A%2F%2Fgithub.com%2FCloudHostingSetup%2Fgcp-initial-setup&cloudshell_tutorial=tutorial.md&show=terminal)

When Cloud Shell asks whether you **trust** this repository, choose
**Trust** so the setup script can run.

## What the setup does

- Creates a Google Cloud project for your website (or uses one you choose)
- Connects your billing account to it (Google bills you directly)
- If your organization only allows its own accounts (Google's default for new
  organizations), adds **only** CloudHostingSetup.com to the allowed list for
  this one project
- Turns on the Compute Engine API so servers can be created
- Gives `support@cloudhostingsetup.com` the **Editor** and **Project IAM
  Admin** roles on this project

It never touches your billing details or payment information. You can see
exactly what it runs in [`setup.sh`](setup.sh).

## Removing our access

In the Google Cloud console, open **IAM & Admin → IAM**, find
`support@cloudhostingsetup.com`, and click the trash icon.

## Questions

Email support@cloudhostingsetup.com.
