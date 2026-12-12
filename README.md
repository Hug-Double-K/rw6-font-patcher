# rw6-font-patcher

Small Korean font packs and a watch-side patcher, for Redmi Watch 6 (firmware 3.100.043).
Redmi Watch 6에서 한글 글꼴을 조금 작게 바꿔 주는 글꼴 묶음과, 워치 화면에서 그 묶음을 받아 쓰는 패처예요.

> **비공식 프로젝트예요.** Xiaomi, Redmi와 관계가 없고, 그 회사들이 만들거나 승인한 것이 아니에요.
> 소프트웨어는 **보증 없이** 있는 그대로 제공돼요. 펌웨어의 글꼴 영역을 직접 고쳐 쓰므로,
> 그로 인해 생기는 기기 문제나 데이터 손실은 **쓰는 사람 책임**이에요. 이해한 뒤에만 쓰세요.

## 들어 있는 것

| 경로 | 내용 |
|---|---|
| `lua/patcher/RW6_Font_Patcher_V2.bin` | 패처 워치페이스. 워치에 설치해요 |
| `lua/patcher/main.lua` | 위 워치페이스 안에 든 시작 코드(본체를 이 저장소에서 받아 실행) |
| `lua/rw6-patcher.lua` | 패처 본체 |
| `pack/miwear.watch.p65/3.100.043/` | 글꼴 묶음 6종과 목록(`list.txt`) |
| `restore-info/miwear.watch.p65/3.100.043/` | 되돌리기용 설명서(원본 조각의 위치와 해시만, 글꼴 데이터 없음) |
| `font/OFL-NanumGothic.txt` | 글꼴 묶음의 라이선스(SIL Open Font License 1.1) |
| `lua/face7/DK_07_Lua_V3.bin` | DoubleK's 7 워치페이스(Lua). 워치에 설치해요 |
| `lua/face7/main.lua`, `face.lua`, `version.txt`, `face7.pak` | 위 워치페이스가 이 저장소에서 받는 코드·판 번호·그림 묶음 |
| `font/OFL-Inter.txt`, `font/OFL-Pretendard.txt` | face7 그림을 그린 글꼴의 라이선스 |

## 글꼴 묶음

모두 나눔고딕(© NHN Corporation)을 바탕으로 했어요. 일부 칸을 80%·85%로 줄이고 이름을 **SmallGothic / 작은고딕**으로 바꾼 수정본이에요.
OFL에 따라 수정본에는 원래 글꼴의 예약 이름을 쓰지 않아요. 원래 글꼴을 만든 곳은 이 묶음을 보증하지 않아요.

| 묶음 | 본문(Regular) | 메뉴(Medium) | 굵게(Demibold) |
|---|---|---|---|
| SmallGothic85Both | 85% | 85% | 100% |
| SmallGothicBody85Menu80 | 85% | 80% | 100% |
| SmallGothic85Body | 85% | 100% | 100% |
| SmallGothic80Body | 80% | 100% | 100% |
| SmallGothic85Medium | 100% | 85% | 100% |
| SmallGothic80Medium | 100% | 80% | 100% |

## 쓰는 법

1. 워치페이스 `.bin`을 설치할 수 있는 폰 앱으로 `RW6_Font_Patcher_V2.bin`을 워치에 설치해요. 원본 백업과 되돌리기에는 폰에 Mi Manager 0.118 이상이 켜져 있어야 해요.
2. 워치에서 패처 워치페이스를 고르면, 패처가 폰 연결을 통해 이 저장소에서 본체를 받아요.
3. [패치] → 목록에서 묶음 고르기 → 칸마다 받기·쓰기·확인 → 워치가 다시 켜지면 패처를 다시 열고 [이어서].
4. 쓰는 동안 화면을 켜 두고 폰과 가까이 두세요. `/data`에 15MB 이상 빈 공간이 필요해요.

## 원본 백업과 되돌리기

샤오미 원본 글꼴은 이 저장소에 넣지 않아요. 대신 **처음 패치하기 전에 워치가 자기 원본 글꼴을 폰에 백업**해요.

1. 처음 [패치]를 고르면 "원본 백업" 단계가 먼저 나와요. 워치가 글꼴 세 칸(약 28MB)을 조각으로 읽어 폰의 **Mi Manager(0.118 이상)** 에 올려요.
2. Mi Manager는 받은 조각의 해시를 돌려주고, 패처는 그것을 `restore-info/`의 원본 해시와 맞춰 봐요. 모두 맞아야 백업이 끝나요.
3. [되돌리기]를 누르면 폰에 둔 백업 조각을 받아 원래 글꼴로 써요(패치와 같은 받기·쓰기·확인 순서).

- 이미 다른 글꼴로 바꾼 워치는 해시가 맞지 않아 백업할 수 없어요. 그때는 "그래도 패치"를 고를 수 있지만, 그 뒤로는 [되돌리기]를 쓸 수 없어요.
- 백업은 폰의 Mi Manager 앱 저장소에 있어요. 앱을 지우면 백업도 사라져요.
- `restore-info/`에는 원본 글꼴의 위치와 해시만 있고, 글꼴 데이터는 없어요.

## face7 워치페이스 (DoubleK's 7)

물결 배경에 시간·날짜·배터리·날씨·심박·걸음을 보여 주는 Lua 워치페이스예요. 처음 켜면 이 저장소에서 그림 묶음(`face7.pak`)을 받아 워치에 풀어 두고 써요.
숫자와 글자 그림은 Inter와 Pretendard(둘 다 SIL Open Font License 1.1)로 그렸고, 아이콘과 배경은 직접 그렸어요.

## 라이선스

- 이 저장소의 코드(`lua/`)는 MIT 라이선스예요. `LICENSE`를 보세요.
- 글꼴 묶음(`pack/`)은 SIL Open Font License 1.1이에요. `font/OFL-NanumGothic.txt`를 보세요.
- face7 그림을 그린 글꼴: Inter(`font/OFL-Inter.txt`), Pretendard(`font/OFL-Pretendard.txt`).
- Xiaomi, Redmi, Mi는 각 소유자의 상표예요. 여기서는 어떤 기기용인지 알리려고만 써요.
