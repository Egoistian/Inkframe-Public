# Inkframe Public

**OpenAI에서 받은 무료 API 크레딧으로 Mac에서 이미지를 만들고 편집하세요.** Codex나 Claude Code에 장면을 설명하면 연결한 스킬이 프롬프트와 설정을 채웁니다. 예상 비용을 확인한 뒤 앱에서 직접 생성을 시작합니다.

[설치](#설치) · [스킬 연결](#스킬-연결) · [유료 크레딧 사용 주의](#유료-크레딧-사용-주의) · [개인정보](#개인정보와-저장-위치) · [검증 결과](#구현과-검증) · [English](README.md)

![Use Free API Credits — GPT Image 2.6 Flare와 Sunburst로 이미지 생성 및 편집](docs/images/credits.ko.svg)

**macOS 14+ · SwiftUI · 한국어 UI · 소스 빌드**<br>
무료 크레딧은 [OpenAI의 대상 계정](https://help.openai.com/en/articles/20001626-api-credits-benefit-for-eligible-chatgpt-subscriptions)에 지급됩니다.

**주의 · 유료 크레딧이 사용될 수 있습니다.** Inkframe은 무료 크레딧만 쓰도록 제한할 수 없습니다. 유료 사용을 피하려면 [무료 잔액과 결제 설정을 확인](#유료-크레딧-사용-주의)하세요. **유료 잔액이 있거나 결제 조건이 불확실하면 생성·편집·일괄 생성을 시작하지 마세요.**

![Moonrise 프로젝트에 입력된 프롬프트, 3072 × 1024 크기와 표준 화질 설정. 생성 결과는 0장이다.](docs/images/workspace.png)

*Moonrise 프로젝트에 3072 × 1024 반복 배경의 프롬프트와 설정이 입력된 상태입니다. 오른쪽 달 아이콘은 빈 갤러리에 표시됩니다. 생성한 이미지는 아직 0장입니다.*

여러 시안을 빠르게 비교할 때는 **Flare**, 세부 표현을 다듬을 때는 **Sunburst**를 선택할 수 있습니다. [두 모델](https://developers.openai.com/api/docs/guides/image-generation/) 모두 이미지 생성과 편집을 지원합니다.

## 설치

**이미지 API 키 없이** 편집 화면과 예상 비용을 확인할 수 있습니다. Xcode 또는 Apple 명령줄 개발 도구(Swift 5.10 이상)와 Python 3.9 이상이 필요합니다.

1. 저장소를 복제하거나 ZIP을 풀고 터미널에서 `Package.swift`가 있는 폴더로 이동하세요.
2. 아래 명령을 실행하세요. 빌드가 끝나면 `dist/Inkframe Public.app`이 열립니다.

```sh
./script/build_and_run.sh --verify
```

빈 **Studio**에서 작업 유형을 고르고 프롬프트를 입력한 뒤 **적용 설정 보기**를 누르세요. 전송할 문구와 크기, 예상 비용을 볼 수 있습니다. 이 단계에서는 이미지 API를 호출하지 않습니다.

## 스킬 연결

**Claude Code에서 요청해도 이미지 생성·편집은 OpenAI의 GPT Image가 처리합니다.** Codex와 Claude Code는 같은 스킬로 프로젝트를 만들고 프롬프트와 설정을 앱에 입력합니다. 이미지 요청은 앱에서 직접 실행할 때 Inkframe에 등록한 OpenAI API 키로 보냅니다. 대화 도구의 사용량은 별도입니다. **API 키는 채팅에 붙여넣지 마세요.**

대화로 입력하고 싶을 때만 같은 폴더에서 [공통 스킬](skills/inkframe-public/SKILL.md)을 연결하세요. Mac에서 직접 입력하는 경우에는 이 단계를 건너뛰어도 됩니다.

```sh
./script/link_skills.py
```

**빌드한 Inkframe Public 창을 열어 두세요.** [Codex](https://developers.openai.com/codex/skills/) 또는 [Claude Code](https://code.claude.com/docs/en/skills)에 로그인하고 이 저장소 폴더에서 새 대화를 시작하세요. 먼저 스킬 이름 없이 앱 이름만 넣어 요청해 보세요.

> 잉크프레임에 ‘달빛숲’ 게임 프로젝트를 새로 만들고, 안개가 낀 소나무 숲을 3072×1024 반복 배경으로 표준 화질 초안에 넣어 줘. 이미지는 생성하지 마.

스킬이 자동 선택되지 않으면 아래처럼 이름을 앞에 붙이세요. 양쪽에서 시험할 때는 프로젝트 이름을 서로 다르게 지정하세요. 아래 두 예시는 같은 Moonrise를 만들므로 하나만 실행하세요.

![Codex는 $inkframe-public, Claude Code는 /inkframe-public로 시작해 Moonrise의 프롬프트와 설정만 입력하는 대화 예시](docs/images/workflow.ko.svg)

<details>
<summary>스킬 호출과 요청문 복사하기</summary>

**Codex**

```text
$inkframe-public Moonrise 게임 프로젝트를 만들고, 달빛과 옅은 안개가 있는 소나무 숲을 3072 × 1024 반복 배경으로 설정해 줘. 표준 화질로, 생성은 하지 마.
```

**Claude Code**

```text
/inkframe-public Moonrise 게임 프로젝트를 만들고, 달빛과 옅은 안개가 있는 소나무 숲을 3072 × 1024 반복 배경으로 설정해 줘. 표준 화질로, 생성은 하지 마.
```

</details>

앱에 **현재 그림의 적용 설정** 창이 열리면 전송할 문구와 설정을 검토하세요. 예시 화면의 **$0.0261**은 한 장을 만들 때의 예상 비용입니다. 문구와 설정에 따라 달라집니다. 여기서 **닫기**를 누르면 설정만 남습니다. 이 단계까지 이미지 API를 호출하지 않습니다.

<details>
<summary>전송할 문구와 예상 비용이 표시된 실제 화면</summary>

<p align="center">
  <img src="docs/images/review.png" width="550" alt="전송할 작업 지침과 프롬프트, 이미지 크기와 예상 비용이 표시된 적용 설정 창">
</p>

</details>

**공통 지침이 실제로 들어갔는지** 확인하려면 앱의 **적용 설정 보기**를 여세요. 새 프로젝트에 그림체와 피할 표현이 없으면 **공통 지침 미적용**입니다. 반복 배경이나 앱 아이콘 같은 작업 유형의 지침은 별도로 들어갈 수 있습니다.

<details>
<summary>앱 열기 권한과 중복 입력 문제 해결</summary>

- **앱이 열려 있을 때** 스킬은 실행 중인 창에 설정을 직접 전달합니다. 앱을 다시 실행하거나 전체 디스크 접근 권한을 부여할 필요가 없습니다. 업데이트 후에는 이전 앱을 종료하고 이 저장소에서 빌드 명령을 다시 실행하세요.
- **앱이 닫혀 있을 때** macOS에 앱 실행을 요청합니다. 비대화형 Codex에서 승인을 받을 수 없어 `No draft was sent`가 나오면 이 폴더의 `dist/Inkframe Public.app`을 직접 열고 같은 요청을 다시 하세요. 다른 복사본이 열려 있으면 먼저 종료하세요.
- **응답이 없거나 `Delivery not confirmed`가 표시될 때** 앱의 프로젝트 목록과 프롬프트부터 확인하세요. 이미 입력됐다면 다시 보내지 마세요. `Draft rejected`라면 진행 중인 작업을 마치고 설정·검토 창을 닫은 뒤 대상을 확인하세요.
- **스킬 응답 읽기** · `common`은 최종 문구에 프로젝트 지침이 하나라도 들어갔는지를 나타냅니다. `styleApplied`는 그림체, `avoidApplied`는 피할 표현의 적용 여부입니다. 빈 내용이나 공백만 있는 지침은 제외됩니다. 피할 표현만 있어도 `common=true`이므로 그림체는 `styleApplied`로 확인하세요.

</details>

<details>
<summary>앱 위치와 스킬 연결 확인·해제</summary>

앱은 `dist/Inkframe Public.app`에 저장됩니다. 다시 빌드할 때는 앱을 먼저 종료하세요. 연결 스크립트는 기존에 같은 이름의 다른 스킬이 있으면 중단합니다. 한쪽에만 연결하려면 `--client codex` 또는 `--client claude`를 붙이세요. 저장소를 옮기기 전에는 `./script/link_skills.py --remove`로 연결을 해제하고 새 위치에서 다시 연결하세요.

앱을 한 번 연 뒤 아래 명령을 실행하세요. `projects`는 로컬 프로젝트 목록을 읽을 수 있으면 이름을 숨기고 `status=ready`를 반환합니다. 앱이 없어도 이전 목록이 남아 있으면 이 응답이 나올 수 있습니다.

```sh
"$HOME/.agents/skills/inkframe-public/scripts/inkframe" projects
"$HOME/.claude/skills/inkframe-public/scripts/inkframe" projects
```

빌드한 앱까지 확인하려면 아래 명령으로 게임 작업 유형을 조회하세요. 두 결과에 `scroll`(반복 배경)이 보이면 두 경로 모두 앱을 호출할 수 있습니다. 이미지 API 키는 필요 없습니다. 실제 대화에서 스킬이 선택되는지는 위 예시로 따로 확인하세요.

```sh
"$HOME/.agents/skills/inkframe-public/scripts/inkframe" types --kind game
"$HOME/.claude/skills/inkframe-public/scripts/inkframe" types --kind game
```

이 저장소에서 대화할 때는 ‘잉크프레임’을 공개용 앱으로 지정합니다. 다른 폴더에서 비슷한 이름의 연동을 함께 사용한다면 ‘잉크프레임 공개용’이라고 명시하거나 Codex에서 `$inkframe-public`, Claude Code에서 `/inkframe-public`을 사용해 구분할 수 있습니다. 이 연동은 공개용 앱에서만 작동합니다.

</details>

<details>
<summary>프로젝트를 지정하는 방법과 요청 예시</summary>

- Codex · `$inkframe-public 하루라는 앱 프로젝트만 만들어 줘.`
- Claude Code · `/inkframe-public 하루 프로젝트에서 파란 수첩 아이콘 한 장의 예상 비용을 알려 줘.`

분류는 게임, 앱, 디자인 중에서 정합니다. 새 프로젝트와 첫 프롬프트를 함께 요청하면 앱이 설정을 확인한 뒤 한 번에 저장합니다. 보관 중인 프로젝트를 포함해 이름이 겹치면 기존 작업을 보존하고 중단합니다. 원본 폴더는 자동으로 연결하지 않습니다.

활성 프로젝트가 하나뿐이고 연결한 폴더가 없으면 이름을 생략할 수 있습니다. 여러 개라면 이름을 지정하거나 **설정 → 폴더 선택**에서 작업 폴더를 연결하세요. 이름을 생략하면 현재 폴더부터 상위 폴더로 올라가며 가장 가까운 연결을 찾습니다. 대상을 하나로 정할 수 없으면 입력을 중단합니다. 폴더를 연결해도 파일이 자동으로 첨부되지는 않습니다.

Moonrise를 만든 뒤에도 다음 명령은 기본 프로젝트 **Studio**를 지정하므로 그대로 실행할 수 있습니다. 이름을 바꿨다면 현재 이름을 쓰세요.

```sh
ik=./skills/inkframe-public/scripts/inkframe
"$ik" types --project Studio
"$ik" preview --project Studio --direct --size 1200x628 --prompt "Three green leaves at sunrise"
```

`preview`는 설정과 예상 비용을 보여 주고 작업 화면을 바꾸지 않습니다. 이 예시는 1200 × 640으로 요청하고 가운데를 1200 × 628로 자르는 설정입니다. 앱에 입력하려면 나머지 인자는 그대로 두고 `preview`를 `open --expect <previewID>`로 바꾸세요. `<previewID>` 자리에 응답에 나온 값을 넣습니다. `status=loaded`와 `generated=false`는 **설정만 입력된 상태**를 뜻합니다.

</details>

## 유료 크레딧 사용 주의

무료 지급분이 부족하거나 만료되면 [구매한 크레딧이 사용될 수 있습니다](https://help.openai.com/en/articles/20001626-api-credits-benefit-for-eligible-chatgpt-subscriptions). Inkframe은 잔액을 조회하거나 차감할 크레딧을 선택하지 않습니다.

1. **무료 지급분을 확인하세요.** [혜택 대상과 활성화 방법](https://developers.openai.com/api/docs/guides/chatgpt-api-credits)을 확인한 뒤 API 키가 속한 조직의 [Credit grants](https://platform.openai.com/settings/organization/billing/credit-grants)에서 남은 금액과 만료일을 확인하세요.
2. **유료 사용 가능성을 확인하세요.** 같은 조직의 [Billing](https://platform.openai.com/settings/organization/billing/overview)에서 구매한 잔액, 자동 충전, 후불 청구 여부를 확인하세요. 자동 충전을 꺼도 이미 구매한 잔액은 사용될 수 있습니다. 유료 사용을 피하려면 이 중 하나라도 해당하거나 확실하지 않을 때 전송을 취소하세요.
3. **전송 전에 예상 비용을 검토하세요.** 이미지 API 키 없이도 **적용 설정 보기**로 프롬프트와 비용을 볼 수 있습니다. 실행하려면 **API 연결 → 모델 접근 확인**에서 키를 확인하세요. 확인한 키는 Mac 키체인에 저장됩니다. 모델 접근 확인으로 잔액은 확인할 수 없습니다.

**적용 설정 보기**에서는 전송할 문구와 예상 비용을 검토합니다. 실행 전 확인 화면에는 예상 비용 아래에 “무료 크레딧 소진 시 유료 크레딧이 사용될 수 있습니다.”라는 안내가 표시됩니다. **생성 시작**, **편집 시작** 또는 **일괄 생성 시작**을 누르면 요청이 전송됩니다.

일괄 작업의 총 예상 비용은 이미 완료된 항목을 제외한 대기분 기준입니다. 여러 장을 요청하면 작업 도중에 무료 지급분이 소진될 수 있습니다. 매번 잔액을 확인하려면 한 장씩 실행하세요.

**월 예산은 이 Mac의 사용 기록을 기준으로 합니다.** 다음 요청의 예상 비용이 남은 월 예산(기본 월 5달러)을 넘거나 OpenAI가 크레딧 소진을 알리면 다음 전송을 멈춥니다. 다른 앱이나 팀원의 사용량은 포함되지 않으며 [차단이 지연될 수 있습니다](https://help.openai.com/en/articles/8264644-setting-up-and-managing-prepaid-api-billing). 월 예산으로 유료 크레딧 사용을 막을 수는 없습니다. 응답이 끊겼다면 다시 보내기 전에 [OpenAI 사용량](https://platform.openai.com/usage)을 확인하세요.

## 개인정보와 저장 위치

| 단계 | 어떤 정보가 전달되나요? |
| --- | --- |
| Codex·Claude Code에서 대화 | 입력한 내용, 명령에 넣은 파일 경로와 스킬 응답이 대화에 남을 수 있습니다. `preview`와 `open`은 대상 프로젝트명과 작업 유형, 설정, 첨부 수, 예상 비용을 반환합니다. 최종 문구, 작업 메모, 첨부 파일명은 응답에서 제외합니다. |
| 앱에서 설정 검토 | 스킬이 실행 중인 앱의 사용자 전용 임시 폴더에 설정을 전달합니다. 응답을 기다린 뒤 임시 파일을 정리합니다. 앱은 프롬프트와 선택한 참고 파일 경로를 Mac에 저장합니다. 이 단계에서는 이미지 API를 호출하지 않습니다. |
| 모델 접근 확인 | 앱이 API 키로 OpenAI에 선택한 모델을 조회합니다. 확인한 키는 Mac 키체인에 저장됩니다. |
| 생성·편집·일괄 실행 | 앱이 [최종 문구](Sources/Inkframe/Artwork.swift), 모델·크기 등 생성 설정과 선택한 참고 이미지 사본을 OpenAI에 보냅니다. 작업 유형의 이름·지침과 적용한 그림체·피할 표현이 문구에 들어갑니다. 작업 메모와 원본 경로는 자동으로 넣지 않습니다. |

**공유 전 확인하세요.** `projects --list`는 모든 활성 프로젝트 이름과 분류를 표시합니다. 앱 화면에는 최종 문구와 첨부 파일명이 보일 수 있고, 이미지에 보이는 얼굴이나 문서 내용은 메타데이터를 제거해도 그대로 남습니다.

- `~/Library/Application Support/Inkframe Public/`에 프로젝트, 설정, 메모와 연결 경로를 저장합니다.
- `~/Pictures/Inkframe Public/`에 결과 이미지와 작업 기록을 저장합니다. JSON 기록에 프롬프트와 참고 이미지 경로가 들어갈 수 있습니다. 두 폴더 모두 공개 저장소에 올리지 마세요.

<details>
<summary>참고 이미지 형식과 전송 한도</summary>

일반 생성과 일괄 생성 모두 참고 이미지의 방향을 적용하고 위치·작성자 등 원본 메타데이터를 제거합니다. 사진 속 얼굴이나 문서 내용은 그대로 보입니다. 원본은 수정하지 않습니다. JPEG는 JPEG로, PNG와 WebP는 PNG로 다시 저장해 전송하므로 색상이나 파일 크기가 달라질 수 있습니다. 4,800만 화소 이하 정지 이미지를 한 번에 최대 4장까지 첨부할 수 있습니다. 변환에 실패하거나 변환 전후 어느 쪽이든 파일당 20MB, 총 40MB를 초과하면 전송을 중단합니다.

</details>

## 구현과 검증

**0.2.7에서 확인한 범위** · macOS에서 Swift 테스트 48개와 Python 테스트 19개가 통과했습니다.

- Codex 작업 공간 제한 안에서 실행 중인 앱에 새 프로젝트와 설정을 전달했습니다. 앱 실행이 거부됐을 때는 저장 내용이 바뀌지 않았고, 앱을 직접 연 뒤 다시 요청해 입력을 확인했습니다.
- 빈 지침, 그림체만 있는 경우, 피할 표현만 있는 경우와 공통 지침을 끈 경우에 스킬 응답과 실제 전송 예정 문구를 대조했습니다.
- [배포 검사](script/check_privacy.py)는 공개 파일 목록과 문서 그림 6개의 해시를 확인합니다. 새 파일과 커밋에는 별도 검토가 필요합니다.

- **실제 이미지 생성·편집과 청구는 검증하지 않았습니다.** 전송과 예산 중단 동작은 모의 응답으로 검사했습니다.

| 상황 | 앱의 동작 |
| --- | --- |
| 미리보기 후 설정이나 참고 파일이 바뀜 | [스킬](skills/inkframe-public/scripts/inkframe)이 미리보기 ID를 대조하고 [앱](Sources/Inkframe/AgentDraft.swift)이 설정과 파일 해시를 다시 확인합니다. 필요한 경우 교체 전 프롬프트와 설정도 보관합니다. |
| 필요한 크기와 이미지 API의 규격이 다름 | [크기 계산](Sources/Inkframe/OutputSize.swift)에서 요청 크기와 최종 크기를 보여 줍니다. 자르거나 크기를 조정할 때는 원본도 보관합니다. |
| 일괄 작업을 하던 중 연결이 끊김 | [작업 기록](Sources/Inkframe/Batch.swift)에서 완료된 결과를 검사합니다. 전송 여부가 불분명한 작업은 자동으로 재시도하지 않습니다. |
| 첨부한 사진에 위치 정보가 있음 | [전송용 사본](Sources/Inkframe/ReferenceUpload.swift)을 만들 때 방향을 적용하고 원본 메타데이터를 제거합니다. 변환에 실패하면 전송을 중단합니다. |

<details>
<summary>프로젝트별 설정과 일괄 생성</summary>

1. 처음에는 빈 작업 공간 **Studio**만 열립니다. 바로 프롬프트를 입력하거나 작업 유형을 선택하세요. 별도 그림체나 기록이 필요할 때 `+` 버튼으로 프로젝트를 만들고 **⌘P**로 전환하세요.
2. **설정**에서 그림체와 피할 표현을 조정합니다. 작업 메모는 전송 문구에서 빠집니다. **폴더 선택**을 누르면 스킬이 작업 폴더로 프로젝트를 찾을 수 있습니다. 폴더를 연결해도 파일이 자동으로 첨부되지 않습니다.
3. **유형 관리**에서 작업 지침과 출력 크기를 수정합니다. **적용 설정 보기**에서 최종 문구, 크기, 첨부물과 예상 비용을 확인합니다. 스킬 응답에는 최종 문구와 첨부 파일명이 포함되지 않습니다.
4. **일괄 생성**에서 현재 프로젝트 이름으로 작성한 [JSON 작업 목록](Sources/Inkframe/Batch.swift)을 열면 전송 전에 각 문구와 설정을 볼 수 있습니다. 완료된 항목은 같은 요청과 저장한 PNG 크기가 확인되면 건너뜁니다. 전송 후 결과가 불확실한 항목은 자동으로 다시 보내지 않습니다.

</details>

<details>
<summary>오프라인 테스트와 확인한 범위</summary>

대화에서 자동 선택을 확인하려면 두 클라이언트에서 스킬 이름 없이 서로 다른 프로젝트를 요청하세요. 앱에 프로젝트와 첫 프롬프트가 저장되고 `status=loaded`, `generated=false`가 반환되는지 확인합니다. `projects`나 `preview`만으로는 저장까지 확인할 수 없습니다.

Swift 테스트는 전체 Xcode에서 실행하세요. Python 테스트와 공개 전 검사는 Apple 명령줄 개발 도구 환경에서도 실행할 수 있습니다.

```sh
swift test
python3 -m unittest discover -s Tests -p 'test_*.py'
python3 script/check_privacy.py
```

</details>

<details>
<summary>소스 공유 전 개인정보 검사</summary>

작업 폴더를 통째로 압축하면 Git이 무시하는 `.build/`의 로컬 경로나 캐시가 포함될 수 있습니다. 아래 명령은 [검사 스크립트](script/check_privacy.py)에 등록된 파일만 새 ZIP에 넣습니다. 기존 ZIP은 덮어쓰지 않습니다.

```sh
python3 script/check_privacy.py --zip ../Inkframe-Public-source.zip
```

Git으로 공개할 때는 커밋할 파일과 작성자 이름·이메일을 확인하세요. GitHub의 [비공개용 이메일](https://docs.github.com/en/account-and-profile/how-tos/email-preferences/setting-your-commit-email-address)을 사용해도 작성자 이름은 커밋에 남습니다. 새 저장소에 기존 훅이 없을 때는 `git config --local core.hooksPath .githooks`로 푸시 전 검사를 켤 수 있습니다. 이 훅은 삭제된 파일을 포함해 커밋 이력을 검사합니다. 다른 복제본과 웹 업로드에는 적용되지 않으며, 실명과 자유 형식 문구는 직접 검토해야 합니다.

문서 그림 여섯 개는 `docs/images/` 안의 경로와 SHA-256이 `FIGURES`에 등록된 값과 일치해야 합니다. 그림을 교체할 때는 화면에 보이는 개인정보와 메타데이터를 모두 확인한 뒤 승인한 값을 갱신하세요. 대표 그림과 대화 예시는 설명용 SVG이고 앱 화면 두 장은 임시 작업 공간에서 촬영했습니다. 설치할 때 예시 프로젝트는 추가되지 않습니다.

</details>
