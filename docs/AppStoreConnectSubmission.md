# BizNote Desk macOS App Store Connect Submission

## Release Choices

- Platform: macOS
- Bundle ID: `com.fakuku.biznote.mac`
- Version: `1.1.3`
- Build: `14`
- Price: Free
- Release mode: Automatic release after approval
- Primary metadata language: Korean
- Category: Productivity
- Secondary category: Business

## App Information

### Name

BizNote Desk

### Subtitle

명함과 업무 기록을 한곳에서 관리

### Category

Productivity

### Secondary Category

Business

### Age Rating

일반 업무용 생산성 앱 기준으로 설문 작성. 사용자 생성 콘텐츠, 웹 브라우징, 도박, 폭력, 성인 콘텐츠가 없다면 낮은 연령 등급으로 산정될 가능성이 높음.

## Version Metadata

### Promotional Text

회의록, 업무일지, 전시회 기록, 명함 정보를 Mac에서 정리하고 iCloud로 관리하세요.

### Description

BizNote는 비즈니스 현장에서 필요한 노트와 명함 정보를 한곳에서 관리할 수 있는 macOS용 업무 기록 앱입니다.

회의록, 업무일지, 전시회 기록 등 업무 상황에 맞는 템플릿으로 기록을 빠르게 작성하고, 명함 이미지를 인식해 연락처 정보를 정리할 수 있습니다. 필요한 정보는 카테고리와 태그로 분류하고, iCloud를 통해 같은 계정의 기기에서 데이터를 관리할 수 있습니다.

주요 기능:

- 업무 노트, 회의록, 전시회 기록 작성
- 명함 이미지 인식 및 연락처 정보 정리
- 카테고리와 태그 기반 분류
- iCloud 기반 데이터 동기화
- 캘린더와 미리알림 연동
- PDF 및 스프레드시트 형식 내보내기

BizNote는 반복되는 업무 기록을 간결하게 정리하고, 현장에서 얻은 사람과 일정 정보를 놓치지 않도록 돕습니다.

### Keywords

비즈노트,업무노트,명함관리,회의록,업무일지,전시회,연락처,생산성,비즈니스,노트

### What's New

**한국어**

- 저장된 노트에서 긴 본문을 끝까지 스크롤해 읽을 수 있습니다.
- 노트와 템플릿에 입력한 텍스트에 라이트·다크 모드의 기본 글자색을 적용해 읽기 쉽게 개선했습니다.

**English**

- Scroll to the end of long text in saved notes.
- Saved note and template text uses the system's primary text color for readability in light and dark mode.

### Support URL

https://fakukulab.github.io/BizNoteforMac/support.html

### Marketing URL

https://fakukulab.github.io/BizNoteforMac/

### Privacy Policy URL

https://fakukulab.github.io/BizNoteforMac/privacy.html

### Copyright

© 2026 fakuku. All rights reserved.

## App Review Information

### Contact

App Store Connect에 저장된 심사 연락 담당자의 이름, 전화번호, 이메일을 제출 전에 확인합니다.

### Demo Account

Not required.

### Notes

**1.1.3 (14) 변경 및 확인 방법**

- 노트를 만들고 자유 메모에 여러 줄을 입력합니다. 체크 버튼으로 편집을 종료하거나 노트를 다시 연 뒤, 읽기 상태에서 마지막 줄까지 스크롤할 수 있는지 확인합니다.
- 회의록, 전시회 기록, 업무일지 또는 사용자 정의 템플릿에 텍스트를 입력하고 편집을 종료합니다. 라이트 모드와 다크 모드에서 저장된 값이 또렷하게 표시되는지 확인합니다.

BizNote는 업무 노트, 회의록, 전시회 기록, 명함 정보를 관리하는 macOS 생산성 앱입니다.

로그인은 필요하지 않습니다. iCloud 동기화 기능은 사용자의 Apple ID와 iCloud 설정을 사용합니다.

앱 권한 사용 목적:

- Camera: 명함을 촬영하고 텍스트를 인식하기 위해 사용합니다.
- Contacts: 검토한 명함 정보를 연락처에 저장하고 중복 여부를 확인하기 위해 사용합니다.
- Calendars: 행사와 업무일지의 주요 행사를 사용자가 선택한 캘린더에 추가하기 위해 사용합니다.
- Reminders: 업무 항목을 미리알림에 추가하기 위해 사용합니다.
- Location: 회의 장소를 지도에서 찾기 위해 사용합니다.
- User Selected Files: 사용자가 선택한 위치로 PDF 또는 스프레드시트 파일을 내보내기 위해 사용합니다.

## App Privacy Draft

App Store Connect의 App Privacy는 실제 데이터 처리 방식에 맞게 최종 확인해야 합니다.

### Likely Data Types

- Contact Info: 명함 또는 연락처 정보를 사용자가 저장하는 경우
- User Content: 노트, 명함 이미지, 첨부파일, 업무 기록
- Location: 장소 검색 또는 현재 위치 기능을 사용하는 경우

### Tracking

No, unless a third-party analytics or advertising SDK tracks users across apps or websites.

### Data Linked to User

If data is stored only on the user's device or private iCloud container and not collected by the developer, App Store Connect answers may differ from data collected by the developer. Confirm before submission.

## Screenshot Plan

Upload macOS screenshots created from sample data only.

Recommended screenshots:

1. Main note list and note detail
2. Business card management or OCR result
3. Meeting minutes or work log template
4. Exhibition management screen
5. Export or iCloud settings screen

## CloudKit 배포 확인

- 공유 컨테이너 `iCloud.com.fakuku.biznote`의 `CD_BusinessCard` 사진 데이터와 Asset 필드를 Production에 배포했습니다.
- Mac과 iPad 개발 빌드에서 신규 명함 사진의 양방향 동기화를 확인했습니다. 기존 명함 사진 보완은 로컬 테스트에서 확인했습니다.

## Build Upload

Sign in to the Apple Developer account for the project team in Xcode > Settings > Accounts before creating the signed archive.

Archive for App Store Connect:

```sh
xcodebuild archive \
    -project BizNoteMac.xcodeproj \
    -scheme BizNoteMac \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -archivePath build/BizNoteMac-AppStore.xcarchive \
    -allowProvisioningUpdates
```

Upload the archive to App Store Connect:

```sh
xcodebuild -exportArchive \
    -archivePath build/BizNoteMac-AppStore.xcarchive \
    -exportPath build/AppStoreConnect \
    -exportOptionsPlist Distribution/ExportOptions-AppStoreConnect.plist \
    -allowProvisioningUpdates
```

After upload, wait for App Store Connect processing to finish, then select the processed build in the `1.1.3` macOS version page. Verify the selected build is `14` before adding it for review.

## Final Submit Checklist

- App record created for macOS
- Bundle ID selected: `com.fakuku.biznote.mac`
- Price set to Free
- Release mode set to Automatic
- Category set to Productivity
- Version metadata entered
- Screenshots uploaded
- Support URL entered
- Marketing URL entered
- Privacy Policy URL entered
- App Privacy completed
- Export Compliance completed
- Uploaded build selected
- App Review contact information entered
- Submit for Review clicked
