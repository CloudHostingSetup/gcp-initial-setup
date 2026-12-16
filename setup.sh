#!/usr/bin/env bash
#
# CloudHostingSetup.com - customer project setup
#
# Run this in Google Cloud Shell, signed in as the owner of the project.
# It gives CloudHostingSetup.com the access it needs to build and manage
# your website server (VM) in your own Google Cloud project.
#
# What it does:
#   1. Checks the project exists and has billing turned on
#   2. If your organization blocks outside accounts ("Domain restricted
#      sharing"), adds ONLY CloudHostingSetup.com's Google Workspace to the
#      allowed list for THIS project. Everything else stays protected.
#   3. Turns on the Compute Engine API (needed to create servers)
#   4. Grants support@cloudhostingsetup.com the Editor and
#      Project IAM Admin roles on this project
#
# It never touches your billing details or payment information.
#
# Usage:  bash setup.sh PROJECT_ID

set -uo pipefail

# ---- CloudHostingSetup.com settings ---------------------------------------
CHS_EMAIL="support@cloudhostingsetup.com"
CHS_CUSTOMER_ID="C0263pqnt"            # CHS Google Workspace customer ID
CHS_ROLES=("roles/editor" "roles/resourcemanager.projectIamAdmin")
APIS=("compute.googleapis.com")
DRS_CONSTRAINT="iam.allowedPolicyMemberDomains"
MANAGED_DRS_CONSTRAINT="iam.managed.allowedPolicyMembers"
# ---------------------------------------------------------------------------

GREEN=$'\e[32m'; RED=$'\e[31m'; YELLOW=$'\e[33m'; BOLD=$'\e[1m'; RESET=$'\e[0m'
step()  { echo; echo "${BOLD}==> $*${RESET}"; }
ok()    { echo "${GREEN}    OK:${RESET} $*"; }
warn()  { echo "${YELLOW}    NOTE:${RESET} $*"; }
fail()  {
  echo
  echo "${RED}${BOLD}SETUP STOPPED:${RESET} $*"
  echo
  echo "Nothing harmful was changed. Please send a screenshot of this window"
  echo "to ${CHS_EMAIL} and we'll help you finish."
  exit 1
}

PROJECT_ID="${1:-$(gcloud config get-value project 2>/dev/null)}"
[[ -z "${PROJECT_ID}" || "${PROJECT_ID}" == "(unset)" ]] && \
  fail "No project was selected. Run:  bash setup.sh YOUR_PROJECT_ID"

ME="$(gcloud config get-value account 2>/dev/null)"
[[ -z "${ME}" ]] && fail "You don't appear to be signed in to Google Cloud."

echo "${BOLD}CloudHostingSetup.com project setup${RESET}"
echo "  Project:     ${PROJECT_ID}"
echo "  Signed in:   ${ME}"
echo "  Access for:  ${CHS_EMAIL}"

gcloud config set project "${PROJECT_ID}" >/dev/null 2>&1

# 1. Project and billing --------------------------------------------------
step "Checking your project"
gcloud projects describe "${PROJECT_ID}" --format='value(projectId)' >/dev/null 2>&1 \
  || fail "Project '${PROJECT_ID}' wasn't found, or your account can't open it."
ok "Project found"

BILLING_CREATE_URL="https://console.cloud.google.com/billing/create"
BILLING="$(gcloud billing projects describe "${PROJECT_ID}" \
  --format='value(billingEnabled)' 2>/dev/null)"
if [[ "${BILLING,,}" == "true" ]]; then
  ok "Billing is on"
else
  warn "This project isn't connected to a billing account yet. Let's fix that."
  # Billing accounts this person can use: "<id><TAB><name>"
  mapfile -t ACCTS < <(gcloud billing accounts list --filter='open=true' \
    --format='value(name,displayName)' 2>/dev/null)

  if (( ${#ACCTS[@]} == 0 )); then
    fail "You don't have a billing account yet. Open this link, add a payment
method, then run this setup again:

    ${BILLING_CREATE_URL}

Google bills you directly. CloudHostingSetup.com never sees your card."
  fi

  if (( ${#ACCTS[@]} == 1 )); then
    CHOICE=1
    echo "    We found your billing account: $(cut -f2 <<<"${ACCTS[0]}")"
    read -r -p "    Connect it to project ${PROJECT_ID}? [Y/n] " ANSWER
    [[ "${ANSWER,,}" == n* ]] && fail "Billing is required to create a server."
  else
    echo "    You have more than one billing account:"
    for i in "${!ACCTS[@]}"; do
      echo "      $((i + 1))) $(cut -f2 <<<"${ACCTS[$i]}")"
    done
    read -r -p "    Type the number of the one to use and press Enter: " CHOICE
    [[ "${CHOICE}" =~ ^[0-9]+$ ]] && (( CHOICE >= 1 && CHOICE <= ${#ACCTS[@]} )) \
      || fail "That wasn't one of the numbers listed."
  fi

  ACCT_ID="$(cut -f1 <<<"${ACCTS[$((CHOICE - 1))]}")"
  ACCT_ID="${ACCT_ID#billingAccounts/}"
  gcloud billing projects link "${PROJECT_ID}" --billing-account="${ACCT_ID}" \
    >/dev/null 2>&1 \
    || fail "Couldn't connect the billing account to this project. You may
need to be an administrator of that billing account."
  ok "Billing account connected"
fi

# 2. Domain restricted sharing --------------------------------------------
step "Checking your organization's sharing rules"
ORG_ID="$(gcloud projects get-ancestors "${PROJECT_ID}" \
  --format='csv[no-heading](id,type)' 2>/dev/null \
  | awk -F, '$2=="organization"{print $1}')"

if [[ -z "${ORG_ID}" ]]; then
  ok "This project isn't in an organization, so no sharing rules apply"
else
  ok "Organization ${ORG_ID}"

  # Newer managed version of the rule: can't be safely changed by script.
  MANAGED="$(gcloud org-policies describe "${MANAGED_DRS_CONSTRAINT}" \
    --project="${PROJECT_ID}" --effective --format=json 2>/dev/null || true)"
  if grep -q '"enforce": true' <<<"${MANAGED}"; then
    fail "Your organization uses the newer '${MANAGED_DRS_CONSTRAINT}' sharing
rule, which needs a manual change."
  fi

  EFFECTIVE="$(gcloud org-policies describe "${DRS_CONSTRAINT}" \
    --project="${PROJECT_ID}" --effective --format=json 2>/dev/null || true)"

  # Decide: none | already | needed
  DRS_STATE="$(POLICY_JSON="${EFFECTIVE}" python3 - "${CHS_CUSTOMER_ID}" 2>/dev/null <<'PY'
import json, os, sys
chs = sys.argv[1].lower()
try:
    pol = json.loads(os.environ.get("POLICY_JSON") or "")
except Exception:
    print("none"); sys.exit()
rules = (pol.get("spec") or {}).get("rules") or []
allowed = []
for r in rules:
    if r.get("allowAll"):
        print("none"); sys.exit()
    allowed += (r.get("values") or {}).get("allowedValues") or []
if not allowed:
    print("none")
elif any(v.lower().split(":")[-1] == chs for v in allowed):
    print("already")
else:
    print("needed")
PY
)"
  [[ -z "${DRS_STATE}" ]] && DRS_STATE="none"

  case "${DRS_STATE}" in
    none)    ok "No domain restriction is blocking outside accounts" ;;
    already) ok "CloudHostingSetup.com is already on the allowed list" ;;
    needed)
      warn "Your organization only allows its own accounts (this is Google's default)."
      warn "Adding ONLY CloudHostingSetup.com to the allowed list for this project..."

      gcloud organizations add-iam-policy-binding "${ORG_ID}" \
        --member="user:${ME}" --role="roles/orgpolicy.policyAdmin" \
        --condition=None --quiet >/dev/null 2>&1 \
        || fail "Your account couldn't give itself permission to change
organization policies. Please run this as the organization's administrator."
      ok "Gave ${ME} the Organization Policy Administrator role"

      POLICY_FILE="$(mktemp)"
      cat >"${POLICY_FILE}" <<EOF
name: projects/${PROJECT_ID}/policies/${DRS_CONSTRAINT}
spec:
  inheritFromParent: true
  rules:
  - values:
      allowedValues:
      - ${CHS_CUSTOMER_ID}
EOF
      # New permissions can take a minute or two to take effect.
      SET_OK=""
      for i in $(seq 1 12); do
        if gcloud org-policies set-policy "${POLICY_FILE}" --quiet >/dev/null 2>&1; then
          SET_OK=1; break
        fi
        echo "    Waiting for Google to apply the new permission... (${i}/12)"
        sleep 15
      done
      rm -f "${POLICY_FILE}"
      [[ -z "${SET_OK}" ]] && fail "Couldn't update the sharing rule for this project."
      ok "CloudHostingSetup.com added to this project's allowed list"
      ;;
  esac
fi

# 3. APIs -----------------------------------------------------------------
step "Turning on the services needed to create servers (about a minute)"
gcloud services enable "${APIS[@]}" --project="${PROJECT_ID}" --quiet \
  || fail "Couldn't turn on: ${APIS[*]}"
ok "Enabled: ${APIS[*]}"

# 4. Grant CHS access -----------------------------------------------------
step "Giving ${CHS_EMAIL} access to this project"
for ROLE in "${CHS_ROLES[@]}"; do
  GRANTED=""
  for i in $(seq 1 12); do
    if gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
         --member="user:${CHS_EMAIL}" --role="${ROLE}" \
         --condition=None --quiet >/dev/null 2>&1; then
      GRANTED=1; break
    fi
    echo "    Waiting for the sharing rule to take effect... (${i}/12)"
    sleep 15
  done
  [[ -z "${GRANTED}" ]] && fail "Couldn't grant ${ROLE} to ${CHS_EMAIL}."
  ok "Granted ${ROLE}"
done

echo
echo "${GREEN}${BOLD}ALL DONE!${RESET}"
echo
echo "CloudHostingSetup.com now has access to project: ${BOLD}${PROJECT_ID}${RESET}"
echo "Please email ${CHS_EMAIL} with your project ID (${PROJECT_ID})"
echo "so we can start building your server."
