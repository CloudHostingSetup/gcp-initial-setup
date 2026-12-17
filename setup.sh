#!/usr/bin/env bash
#
# CloudHostingSetup.com - Google Cloud initial setup
#
# Run this in Google Cloud Shell. It asks a couple of simple questions and:
#   1. Creates a Google Cloud project for your website (or uses one you pick)
#   2. Connects your billing account to it (Google bills you directly)
#   3. If your organization blocks outside accounts ("Domain restricted
#      sharing"), adds ONLY CloudHostingSetup.com's Google Workspace to the
#      allowed list for THIS project. Everything else stays protected.
#   4. Turns on the Compute Engine API (needed to create servers)
#   5. Gives support@cloudhostingsetup.com the Editor and Project IAM Admin
#      roles on this project
#
# It never sees your payment details.
#
# Usage:  bash setup.sh              (asks which project to use)
#         bash setup.sh PROJECT_ID   (uses that project)

set -uo pipefail

# ---- CloudHostingSetup.com settings ---------------------------------------
CHS_EMAIL="support@cloudhostingsetup.com"
CHS_CUSTOMER_ID="C0263pqnt"            # CHS Google Workspace customer ID
CHS_ROLES=("roles/editor" "roles/resourcemanager.projectIamAdmin")
APIS=("compute.googleapis.com")
DRS_CONSTRAINT="iam.allowedPolicyMemberDomains"
MANAGED_DRS_CONSTRAINT="iam.managed.allowedPolicyMembers"
BILLING_CREATE_URL="https://console.cloud.google.com/billing/create"
# ---------------------------------------------------------------------------

GREEN=$'\e[32m'; RED=$'\e[31m'; YELLOW=$'\e[33m'; CYAN=$'\e[36m'
BOLD=$'\e[1m'; RESET=$'\e[0m'
step()  { echo; echo "${BOLD}==> $*${RESET}"; }
ok()    { echo "${GREEN}    OK:${RESET} $*"; }
warn()  { echo "${YELLOW}    NOTE:${RESET} $*"; }
ask()   { echo; echo "${CYAN}${BOLD}QUESTION:${RESET} $*"; }

# Run gcloud (always --quiet). Its error text is kept in ERR_FILE so that,
# if the setup stops, we can show Google's actual message. A successful call
# clears it, so ERR_FILE only ever holds the most recent failure.
ERR_FILE="$(mktemp)"
trap 'rm -f "${ERR_FILE}"' EXIT
g() {
  gcloud --quiet "$@" 2>"${ERR_FILE}"
  local rc=$?
  (( rc == 0 )) && : >"${ERR_FILE}"
  return "${rc}"
}

fail()  {
  echo
  echo "${RED}${BOLD}SETUP STOPPED:${RESET} $*"
  local detail last
  # gcloud puts its main "ERROR: ..." line first, then details; show that
  # line plus the final summary line (if different).
  detail="$(grep -m1 '^ERROR:' "${ERR_FILE}" 2>/dev/null)"
  last="$(grep -v '^[[:space:]]*$' "${ERR_FILE}" 2>/dev/null | tail -n 1)"
  [[ -n "${last}" && "${last}" != "${detail}" ]] && detail="${detail:+${detail}
}${last}"
  if [[ -n "${detail}" ]]; then
    echo
    echo "    Google's message:"
    sed 's/^/    /' <<<"${detail}"
  fi
  echo
  echo "Some steps may already be done. Nothing is broken."
  echo "Please take a screenshot of this window and email it to"
  echo "${CHS_EMAIL}. We'll help you finish."
  exit 1
}

clear
echo "${BOLD}Welcome! This sets up your Google Cloud account for CloudHostingSetup.com.${RESET}"
echo "It takes a few minutes. When it asks a question, type your answer and press Enter."

ME="$(gcloud --quiet config get-value account 2>/dev/null)"
[[ -z "${ME}" ]] && fail "You don't appear to be signed in to Google Cloud."
ok "Signed in as ${ME}"

# 0. Choose or create the project ------------------------------------------
create_project() {
  ask "What is your website address? (for example: mybusiness.com)"
  read -r -p "    Website: " SITE
  SITE="${SITE,,}"; SITE="${SITE#http://}"; SITE="${SITE#https://}"
  SITE="${SITE#www.}"; SITE="${SITE%%/*}"; SITE="${SITE// /}"
  [[ -z "${SITE}" ]] && fail "No website address was entered."

  # Project IDs: 6-30 chars, lowercase letters/digits/hyphens, start with a letter
  local base
  base="$(tr -c 'a-z0-9' '-' <<<"${SITE}" | tr -s '-' | sed 's/^-*//; s/-*$//')"
  [[ "${base}" =~ ^[a-z] ]] || base="site-${base}"
  base="${base:0:20}"; base="${base%-}"

  local org_args=()
  mapfile -t ORGS < <(gcloud --quiet organizations list --format='value(ID)' 2>/dev/null)
  (( ${#ORGS[@]} == 1 )) && org_args=(--organization="${ORGS[0]}")

  step "Creating a Google Cloud project for ${SITE}"
  local candidate
  for attempt in 1 2 3 4; do
    if (( attempt == 1 )); then candidate="${base}-web"
    else candidate="${base}-web-$(( RANDOM % 90000 + 10000 ))"; fi
    if g projects create "${candidate}" --name="${base} website" \
         "${org_args[@]}" >/dev/null; then
      PROJECT_ID="${candidate}"
      ok "Created project ${PROJECT_ID}"
      return
    fi
  done
  fail "Couldn't create a project for ${SITE}."
}

PROJECT_ID="${1:-}"
if [[ -z "${PROJECT_ID}" ]]; then
  mapfile -t PROJS < <(gcloud --quiet projects list --sort-by=createTime \
    --format='value(projectId)' 2>/dev/null)
  if (( ${#PROJS[@]} == 0 )); then
    create_project
  else
    ask "Which Google Cloud project should we use for your website?"
    echo "    If you already created a project for your website, type the number"
    echo "    next to its name. If not, type the letter N. Then press Enter."
    echo
    echo "      N) Create a new project"
    for i in "${!PROJS[@]}"; do
      echo "      $((i + 1))) ${PROJS[$i]}"
    done
    read -r -p "    Type a number (or N) and press Enter: " CHOICE
    if [[ "${CHOICE,,}" == n* ]]; then
      create_project
    elif [[ "${CHOICE}" =~ ^[0-9]+$ ]] && (( CHOICE >= 1 && CHOICE <= ${#PROJS[@]} )); then
      PROJECT_ID="${PROJS[$((CHOICE - 1))]}"
    else
      fail "That wasn't one of the choices listed."
    fi
  fi
fi

gcloud --quiet config set project "${PROJECT_ID}" >/dev/null 2>&1
g projects describe "${PROJECT_ID}" --format='value(projectId)' >/dev/null \
  || fail "Project '${PROJECT_ID}' wasn't found, or your account can't open it."
ok "Using project ${PROJECT_ID}"

step "Getting your project ready (about 30 seconds)"
g services enable cloudbilling.googleapis.com orgpolicy.googleapis.com \
  cloudresourcemanager.googleapis.com --project="${PROJECT_ID}" >/dev/null \
  || fail "Couldn't turn on the Google services this setup needs."
ok "Project is ready"

# 1. Billing ----------------------------------------------------------------
step "Checking billing"
BILLING="$(gcloud --quiet billing projects describe "${PROJECT_ID}" \
  --format='value(billingEnabled)' 2>/dev/null)"
if [[ "${BILLING,,}" == "true" ]]; then
  ok "Billing is already connected"
else
  # Billing accounts this person can use: "<id><TAB><name>"
  for attempt in 1 2 3; do
    mapfile -t ACCTS < <(gcloud --quiet billing accounts list --filter='open=true' \
      --format='value(name,displayName)' 2>/dev/null)
    (( ${#ACCTS[@]} > 0 )) && break
    (( attempt == 3 )) && fail "We still can't find a billing account."
    echo
    warn "You need a billing account. This is where you add your credit card."
    warn "Google bills you directly. CloudHostingSetup.com never sees your card."
    echo
    echo "    1. Click this link (it opens a new tab):"
    echo "       ${BOLD}${BILLING_CREATE_URL}${RESET}"
    echo "    2. Follow Google's steps to add your payment method."
    echo "    3. When you're finished, CLOSE that tab. You'll be back here."
    echo
    read -r -p "    Then press Enter here to continue... " _
  done

  if (( ${#ACCTS[@]} == 1 )); then
    CHOICE=1
    ask "We found your billing account: $(cut -f2 <<<"${ACCTS[0]}")"
    read -r -p "    Connect it to your website project? Type Y and press Enter: " ANSWER
    [[ "${ANSWER,,}" == n* ]] && fail "A billing account is required to create a server."
  else
    ask "You have more than one billing account. Which one should pay for this website?"
    for i in "${!ACCTS[@]}"; do
      echo "      $((i + 1))) $(cut -f2 <<<"${ACCTS[$i]}")"
    done
    read -r -p "    Type a number and press Enter: " CHOICE
    [[ "${CHOICE}" =~ ^[0-9]+$ ]] && (( CHOICE >= 1 && CHOICE <= ${#ACCTS[@]} )) \
      || fail "That wasn't one of the numbers listed."
  fi

  ACCT_ID="$(cut -f1 <<<"${ACCTS[$((CHOICE - 1))]}")"
  ACCT_ID="${ACCT_ID#billingAccounts/}"
  g billing projects link "${PROJECT_ID}" --billing-account="${ACCT_ID}" \
    >/dev/null \
    || fail "Couldn't connect the billing account to this project. You may
need to be an administrator of that billing account."
  ok "Billing account connected"
fi

# 2. Domain restricted sharing --------------------------------------------
step "Checking your organization's sharing rules"
ORG_ID="$(gcloud --quiet projects get-ancestors "${PROJECT_ID}" \
  --format='csv[no-heading](id,type)' 2>/dev/null \
  | awk -F, '$2=="organization"{print $1}')"

if [[ -z "${ORG_ID}" ]]; then
  ok "This project isn't in an organization, so no sharing rules apply"
else
  ok "Organization ${ORG_ID}"

  # Newer managed version of the rule: can't be safely changed by script.
  MANAGED="$(gcloud --quiet org-policies describe "${MANAGED_DRS_CONSTRAINT}" \
    --project="${PROJECT_ID}" --effective --format=json 2>/dev/null || true)"
  if grep -q '"enforce": true' <<<"${MANAGED}"; then
    fail "Your organization uses the newer '${MANAGED_DRS_CONSTRAINT}' sharing
rule, which needs a manual change."
  fi

  EFFECTIVE="$(gcloud --quiet org-policies describe "${DRS_CONSTRAINT}" \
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

      g organizations add-iam-policy-binding "${ORG_ID}" \
        --member="user:${ME}" --role="roles/orgpolicy.policyAdmin" \
        --condition=None >/dev/null \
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
        if g org-policies set-policy "${POLICY_FILE}" >/dev/null; then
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
# Right after billing is connected, Google can take a minute or two before
# it lets these services turn on, so try again for a while before stopping.
ENABLED=""
for i in $(seq 1 8); do
  if g services enable "${APIS[@]}" --project="${PROJECT_ID}" >/dev/null; then
    ENABLED=1; break
  fi
  (( i == 8 )) && break
  echo "    Google is still getting this ready. Waiting... (${i}/8)"
  sleep 20
done
[[ -z "${ENABLED}" ]] && fail "Couldn't turn on: ${APIS[*]}"
ok "Enabled: ${APIS[*]}"

# 4. Grant CHS access -----------------------------------------------------
step "Giving ${CHS_EMAIL} access to this project"
for ROLE in "${CHS_ROLES[@]}"; do
  GRANTED=""
  for i in $(seq 1 12); do
    if g projects add-iam-policy-binding "${PROJECT_ID}" \
         --member="user:${CHS_EMAIL}" --role="${ROLE}" \
         --condition=None >/dev/null; then
      GRANTED=1; break
    fi
    # Only the sharing rule (which can take a few minutes to apply) is worth
    # waiting for. Any other error won't fix itself, so stop right away.
    grep -qiE 'permitted customer|allowedPolicyMember|domain restricted' "${ERR_FILE}" \
      || break
    (( i == 12 )) && break
    echo "    Waiting for the sharing rule to take effect... (${i}/12)"
    sleep 15
  done
  [[ -z "${GRANTED}" ]] && fail "Couldn't grant ${ROLE} to ${CHS_EMAIL}."
  ok "Granted ${ROLE}"
done

echo
echo "${GREEN}${BOLD}ALL DONE!${RESET}"
echo
echo "CloudHostingSetup.com now has access to set up your website server."
echo
echo "  ${BOLD}Your project ID is:  ${CYAN}${PROJECT_ID}${RESET}"
echo
echo "Last step: email that project ID to ${BOLD}${CHS_EMAIL}${RESET}"
echo "We'll take it from here."
