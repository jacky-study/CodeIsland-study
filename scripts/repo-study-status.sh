#!/bin/bash
# repo-study-status.sh — 项目状态检查脚本

set -euo pipefail

META_FILE=".study-meta.json"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

JSON_MODE=false
CHECK_REMOTE=false

for arg in "$@"; do
  case $arg in
    --json) JSON_MODE=true ;;
    --check-remote) CHECK_REMOTE=true ;;
  esac
done

# 基础检测
DIR_NAME=$(basename "$PROJECT_DIR")
NAME_ENDS_WITH_STUDY="no"
[[ "$DIR_NAME" == *-study ]] && NAME_ENDS_WITH_STUDY="yes"

HAS_META="no"
[[ -f "$META_FILE" ]] && HAS_META="yes"

PROJECT_ORIGIN="unknown"
CREATED_BY_REPO_STUDY="no"
if [[ -f "$META_FILE" ]]; then
  MANAGED=$(jq -r '.managedBy.skill // "unknown"' "$META_FILE")
  CREATED=$(jq -r '.managedBy.createdBySkill // false' "$META_FILE")
  if [[ "$MANAGED" == "repo-study" ]]; then
    PROJECT_ORIGIN="repo-study-managed"
    [[ "$CREATED" == "true" ]] && CREATED_BY_REPO_STUDY="yes"
  else
    PROJECT_ORIGIN="non-repo-study"
  fi
fi

# 远程检查
REMOTE_STATUS="unknown"
LOCAL_SHA=""
REMOTE_SHA=""
UPDATE_RECOMMENDED=false
UPDATE_PROMPT=""

if [[ "$CHECK_REMOTE" == true && -f "$META_FILE" ]]; then
  OWNER=$(jq -r '.repo.owner // empty' "$META_FILE")
  REPO=$(jq -r '.repo.name // empty' "$META_FILE")
  LOCAL_SHA=$(jq -r '.repo.commitSha // empty' "$META_FILE")

  if [[ -n "$OWNER" && -n "$REPO" ]]; then
    REMOTE_SHA=$(gh api "repos/${OWNER}/${REPO}/commits/main" --jq '.sha' 2>/dev/null || echo "")
    if [[ -n "$REMOTE_SHA" ]]; then
      if [[ "$REMOTE_SHA" != "$LOCAL_SHA" ]]; then
        REMOTE_STATUS="outdated"
        UPDATE_RECOMMENDED=true
        UPDATE_PROMPT="检测到远程仓库有更新，是否更新源码？"
      else
        REMOTE_STATUS="up-to-date"
      fi
    fi
  fi
fi

# Topics 统计
TOPIC_COUNT=0
QUESTION_COUNT=0
NOTE_COUNT=0
GUIDE_COUNT=0
SKILL_TEMPLATE_COUNT=0
RUNNABLE_SKILL_COUNT=0

if [[ -f "$META_FILE" ]]; then
  TOPIC_COUNT=$(jq '.topics | length' "$META_FILE")
  QUESTION_COUNT=$(jq '[.topics[].progress.questionCount] | add // 0' "$META_FILE")
  NOTE_COUNT=$(jq '[.topics[].progress.noteCount] | add // 0' "$META_FILE")
  GUIDE_COUNT=$(jq '[.topics[].progress.guideCount] | add // 0' "$META_FILE")
  SKILL_TEMPLATE_COUNT=$(jq '[.topics[].progress.skillTemplateCount] | add // 0' "$META_FILE")
  RUNNABLE_SKILL_COUNT=$(jq '[.topics[].progress.runnableSkillCount] | add // 0' "$META_FILE")
fi

# 输出
if [[ "$JSON_MODE" == true ]]; then
  jq -n \
    --arg dir "$PROJECT_DIR" \
    --argjson nameStudy "$([[ "$NAME_ENDS_WITH_STUDY" == "yes" ]] && echo true || echo false)" \
    --argjson hasMeta "$([[ "$HAS_META" == "yes" ]] && echo true || echo false)" \
    --arg origin "$PROJECT_ORIGIN" \
    --argjson createdBy "$([[ "$CREATED_BY_REPO_STUDY" == "yes" ]] && echo true || echo false)" \
    --arg remoteStatus "$REMOTE_STATUS" \
    --arg localSha "$LOCAL_SHA" \
    --arg remoteSha "$REMOTE_SHA" \
    --argjson updateRec "$UPDATE_RECOMMENDED" \
    --arg updatePrompt "$UPDATE_PROMPT" \
    --argjson topicCount "$TOPIC_COUNT" \
    --argjson questionCount "$QUESTION_COUNT" \
    --argjson noteCount "$NOTE_COUNT" \
    --argjson guideCount "$GUIDE_COUNT" \
    --argjson skillTemplateCount "$SKILL_TEMPLATE_COUNT" \
    --argjson runnableSkillCount "$RUNNABLE_SKILL_COUNT" \
    '{
      currentDir: $dir,
      checks: { nameEndsWithStudy: $nameStudy, hasStudyMeta: $hasMeta },
      projectOrigin: $origin,
      createdByRepoStudy: $createdBy,
      remoteCheck: {
        enabled: true,
        status: $remoteStatus,
        localCommitSha: $localSha,
        remoteCommitSha: $remoteSha,
        updateRecommended: $updateRec,
        prompt: $updatePrompt
      },
      summary: {
        topicCount: $topicCount,
        questionCount: $questionCount,
        noteCount: $noteCount,
        guideCount: $guideCount,
        skillTemplateCount: $skillTemplateCount,
        runnableSkillCount: $runnableSkillCount
      }
    }'
else
  echo "Repo Study Status"
  echo "Current Directory: $PROJECT_DIR"
  echo "Directory Suffix (*-study): $NAME_ENDS_WITH_STUDY"
  echo "Study Meta (.study-meta.json): $HAS_META"
  echo "Project Origin: $PROJECT_ORIGIN"
  echo "Created By repo-study: $CREATED_BY_REPO_STUDY"
  if [[ "$CHECK_REMOTE" == true ]]; then
    echo "Remote Check: $REMOTE_STATUS"
    echo "Local Commit: ${LOCAL_SHA:0:7}"
    echo "Remote Commit: ${REMOTE_SHA:0:7}"
    if [[ "$UPDATE_RECOMMENDED" == true ]]; then
      echo ""
      echo "Update Prompt:"
      echo "$UPDATE_PROMPT"
    fi
  fi
  echo ""
  echo "Topics: $TOPIC_COUNT"
  if [[ "$TOPIC_COUNT" -gt 0 ]]; then
    jq -r '.topics[] | "\(.name) [\(.category)]\n   progress: questions=\(.progress.questionCount) notes=\(.progress.noteCount) guides=\(.progress.guideCount)"' "$META_FILE"
  fi
fi
