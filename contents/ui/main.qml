// SPDX-FileCopyrightText: 2026 VenerisAsgard
// SPDX-License-Identifier: GPL-3.0-only

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC
import "DefaultDictionary.js" as DefaultDictionary
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    implicitWidth: 420
    implicitHeight: 440
    preferredRepresentation: fullRepresentation
    // Ask Plasma not to draw its own applet background; desktop edit-mode handles
    // are owned by the containment and cannot be removed from inside this QML.
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    // Palette: restrained glass surface with warm prompts and clear feedback.
    readonly property color textPrimary: "#f4f2f5"
    readonly property color textSecondary: "#c2bfca"
    readonly property color textSubtle: "#9996a3"
    readonly property color accentGreen: "#72e39a"
    readonly property color accentRed: "#ff7777"
    readonly property color accentWarning: "#e8c77d"

    // The full factory vocabulary is kept in a separate JS module for maintainability.
    readonly property var factoryDefaultWords: DefaultDictionary.words
    readonly property var legacyFactoryWords: DefaultDictionary.previousFactoryWords
    readonly property int currentDictionaryVersion: 15

    // Quiz state.
    property var words: []
    property int currentIndex: -1
    // Remaining indices in the current randomized review cycle (no repeats).
    property var shuffleQueue: []
    property string mode: "empty" // empty | quiz | correct | wrong | done | edit
    property var options: []
    property int selectedOption: -1
    property int sessionCorrect: 0
    property int sessionWrong: 0
    property string loadError: ""
    property bool donationDialogOpen: false

    readonly property var currentWord: currentIndex >= 0 && currentIndex < words.length
                                       ? words[currentIndex] : null
    readonly property int hiddenCount: words.filter(word => word.hidden).length
    readonly property int availableCount: words.filter(word => !word.hidden).length
    readonly property int learnedCount: words.filter(word => !word.hidden && word.learned === true).length
    readonly property real progressFraction: availableCount > 0
                                             ? learnedCount / availableCount : 0

    Component.onCompleted: loadWords()

    function normalizeDictionaryText(value) {
        return String(value === undefined || value === null ? "" : value)
                .trim()
                .toLowerCase()
                .replace(/’/g, "'")
    }

    function makeFactoryEntries() {
        return factoryDefaultWords.map(function (entry) {
            return {
                en: entry.en,
                ru: entry.ru,
                weight: 10,
                hidden: false,
                learned: false
            }
        })
    }

    function migrateLegacyFactoryDictionary(entries) {
        const legacyByEnglish = Object.create(null)
        const storedByEnglish = Object.create(null)

        for (let i = 0; i < legacyFactoryWords.length; ++i) {
            const legacy = legacyFactoryWords[i]
            legacyByEnglish[normalizeDictionaryText(legacy.en)] = legacy
        }

        for (let i = 0; i < entries.length; ++i) {
            const existing = entries[i]
            const key = normalizeDictionaryText(existing.en)
            if (legacyByEnglish[key] && storedByEnglish[key] === undefined)
                storedByEnglish[key] = existing
        }

        const migrated = factoryDefaultWords.map(function (factoryEntry) {
            const key = normalizeDictionaryText(factoryEntry.en)
            const previous = storedByEnglish[key]
            const legacy = legacyByEnglish[key]
            const userChangedTranslation = previous && legacy
                    && normalizeDictionaryText(previous.ru) !== normalizeDictionaryText(legacy.ru)

            return {
                en: factoryEntry.en,
                ru: userChangedTranslation ? previous.ru : factoryEntry.ru,
                weight: previous ? previous.weight : 10,
                hidden: previous ? previous.hidden === true : false,
                learned: previous ? previous.learned === true : false
            }
        })

        // Keep custom words and prevent duplicate English/Russian pairs.
        const currentFactoryByEnglish = Object.create(null)
        for (let i = 0; i < factoryDefaultWords.length; ++i)
            currentFactoryByEnglish[normalizeDictionaryText(factoryDefaultWords[i].en)] = true

        const existingPairs = Object.create(null)
        for (let i = 0; i < migrated.length; ++i) {
            const pairKey = JSON.stringify([
                normalizeDictionaryText(migrated[i].en),
                normalizeDictionaryText(migrated[i].ru)
            ])
            existingPairs[pairKey] = true
        }

        for (let i = 0; i < entries.length; ++i) {
            const custom = entries[i]
            const key = normalizeDictionaryText(custom.en)

            // Drop old factory entries that were intentionally removed from v1.15.
            // Do not let their saved translations or extra senses reintroduce them.
            const legacy = legacyByEnglish[key]
            if (legacy && currentFactoryByEnglish[key] !== true)
                continue

            // Existing factory entries were migrated above. Preserve extra senses
            // added by the user for the same English headword.
            if (legacy) {
                if (normalizeDictionaryText(custom.ru) === normalizeDictionaryText(legacy.ru))
                    continue

                const primaryPrevious = storedByEnglish[key]
                const translationAlreadyApplied = primaryPrevious === custom
                        && normalizeDictionaryText(primaryPrevious.ru) !== normalizeDictionaryText(legacy.ru)
                if (translationAlreadyApplied)
                    continue
            }

            // Factory translations may list several common senses separated by
            // semicolons. Do not re-import one of those senses as a duplicate row.
            let translationAlreadyPresent = false
            for (let j = 0; j < migrated.length; ++j) {
                if (normalizeDictionaryText(migrated[j].en) !== key)
                    continue

                const knownTranslations = String(migrated[j].ru).split(";")
                for (let k = 0; k < knownTranslations.length; ++k) {
                    if (normalizeDictionaryText(knownTranslations[k]) === normalizeDictionaryText(custom.ru)) {
                        translationAlreadyPresent = true
                        break
                    }
                }
                if (translationAlreadyPresent)
                    break
            }

            const pairKey = JSON.stringify([
                normalizeDictionaryText(custom.en),
                normalizeDictionaryText(custom.ru)
            ])
            if (translationAlreadyPresent || existingPairs[pairKey] === true)
                continue

            migrated.push({
                en: custom.en,
                ru: custom.ru,
                weight: custom.weight,
                hidden: custom.hidden === true,
                learned: custom.learned === true
            })
            existingPairs[pairKey] = true
        }

        return migrated
    }

    function loadWords() {
        let parsed = []
        loadError = ""

        try {
            const storedValue = Plasmoid.configuration.words
            const source = typeof storedValue === "string" && storedValue.length > 0
                         ? storedValue : "[]"
            parsed = JSON.parse(source)
        } catch (error) {
            loadError = "Не удалось прочитать сохранённый словарь. Добавьте слова заново."
            parsed = []
        }

        if (!Array.isArray(parsed)) {
            loadError = "Формат сохранённого словаря повреждён. Добавьте слова заново."
            parsed = []
        }

        const cleaned = []
        for (let i = 0; i < parsed.length; ++i) {
            const item = parsed[i]
            if (!item || typeof item.en !== "string" || typeof item.ru !== "string")
                continue

            const english = item.en.trim()
            const russian = item.ru.trim()
            if (english.length === 0 || russian.length === 0)
                continue

            // Preserve the established on-disk format and normalize legacy state.
            const rawWeight = item.weight
            const parsedWeight = typeof rawWeight === "number" && Number.isFinite(rawWeight)
                               ? Math.round(rawWeight) : 10
            const hidden = item.hidden === true

            // Version 1.5 stored learning state only as weight === 0.
            const learned = !hidden && (item.learned === true
                                         || (item.learned === undefined && parsedWeight <= 0))
            const weight = learned || hidden
                           ? 0 : Math.max(1, Math.min(10, parsedWeight))

            cleaned.push({
                en: english,
                ru: russian,
                weight: weight,
                hidden: hidden,
                learned: learned
            })
        }

        let resolved = cleaned
        const storedDictionaryVersion = Number(Plasmoid.configuration.dictionaryVersion || 0)
        const needsDictionaryMigration = storedDictionaryVersion < currentDictionaryVersion

        if (loadError.length === 0 && needsDictionaryMigration) {
            if (cleaned.length === 0) {
                // Fresh installation: seed the filtered factory vocabulary.
                resolved = makeFactoryEntries()
            } else {
                // Upgrade: apply the filtered factory list, preserve matching progress
                // and user translations, remove filtered factory terms, and keep true custom words.
                resolved = migrateLegacyFactoryDictionary(cleaned)
            }

            Plasmoid.configuration.dictionaryMigrationDone = true
            Plasmoid.configuration.dictionaryVersion = currentDictionaryVersion
        }

        words = resolved
        if (loadError.length === 0)
            saveWords()

        shuffleQueue = []
        currentIndex = -1
        selectedOption = -1
        options = []

        if (words.length === 0) {
            mode = "empty"
            return
        }

        nextWord()
    }

    function saveWords() {
        Plasmoid.configuration.words = JSON.stringify(words)
    }

    function normalizeAnswer(value) {
        return value.trim().toLowerCase()
    }

    function shuffleIndices(indices, avoidFirstIndex) {
        const shuffled = indices.slice()

        // Fisher-Yates: unbiased in-place shuffle of the copied index array.
        for (let i = shuffled.length - 1; i > 0; --i) {
            const j = Math.floor(Math.random() * (i + 1))
            const temporary = shuffled[i]
            shuffled[i] = shuffled[j]
            shuffled[j] = temporary
        }

        // Avoid an identical card at the boundary between two cycles when possible.
        if (shuffled.length > 1 && shuffled[0] === avoidFirstIndex) {
            const swapIndex = 1 + Math.floor(Math.random() * (shuffled.length - 1))
            const temporary = shuffled[0]
            shuffled[0] = shuffled[swapIndex]
            shuffled[swapIndex] = temporary
        }

        return shuffled
    }

    function nextWord() {
        selectedOption = -1

        if (words.length === 0) {
            currentIndex = -1
            shuffleQueue = []
            options = []
            mode = "empty"
            return
        }

        const activeIndices = []
        const activeLookup = Object.create(null)
        for (let i = 0; i < words.length; ++i) {
            if (!words[i].hidden && words[i].learned !== true) {
                activeIndices.push(i)
                activeLookup[i] = true
            }
        }

        if (activeIndices.length === 0) {
            currentIndex = -1
            shuffleQueue = []
            options = []
            mode = "done"
            return
        }

        // Remove cards that became learned or hidden since this cycle began.
        let remaining = []
        for (let i = 0; i < shuffleQueue.length; ++i) {
            const index = shuffleQueue[i]
            if (activeLookup[index] === true && index !== currentIndex)
                remaining.push(index)
        }

        // The current cycle is exhausted: create a fresh random permutation.
        // Every active word appears once, and the previous card is not first.
        if (remaining.length === 0)
            remaining = shuffleIndices(activeIndices, currentIndex)

        const nextIndex = remaining.shift()
        shuffleQueue = remaining
        currentIndex = nextIndex
        mode = "quiz"
        createAnswerOptions()
    }

    function createAnswerOptions() {
        if (currentIndex < 0 || currentIndex >= words.length) {
            options = []
            return
        }

        const correctAnswer = words[currentIndex].en
        const seen = Object.create(null)
        const distractors = []
        let candidateCount = 0

        seen[normalizeAnswer(correctAnswer)] = true

        // Reservoir sampling chooses three unique distractors in one pass.
        // This keeps quiz generation light even with a few thousand entries.
        for (let i = 0; i < words.length; ++i) {
            if (i === currentIndex)
                continue

            const candidate = words[i].en
            const normalized = normalizeAnswer(candidate)
            if (seen[normalized] === true)
                continue

            seen[normalized] = true
            ++candidateCount

            if (distractors.length < 3) {
                distractors.push(candidate)
            } else {
                const replacementIndex = Math.floor(Math.random() * candidateCount)
                if (replacementIndex < 3)
                    distractors[replacementIndex] = candidate
            }
        }

        const result = [correctAnswer].concat(distractors)

        // Shuffle only the four displayed choices.
        for (let i = result.length - 1; i > 0; --i) {
            const j = Math.floor(Math.random() * (i + 1))
            const temporary = result[i]
            result[i] = result[j]
            result[j] = temporary
        }

        options = result
    }

    function answerQuestion(optionIndex) {
        if (mode !== "quiz" || currentIndex < 0
                || optionIndex < 0 || optionIndex >= options.length)
            return

        selectedOption = optionIndex
        const updatedWords = words.slice()
        const updatedWord = Object.assign({}, updatedWords[currentIndex])
        const isCorrect = options[optionIndex] === updatedWord.en

        if (isCorrect) {
            updatedWord.weight = Math.max(0, updatedWord.weight - 1)
            updatedWord.learned = updatedWord.weight === 0
            sessionCorrect += 1
            mode = "correct"
        } else {
            updatedWord.weight = Math.min(10, updatedWord.weight + 1)
            updatedWord.learned = false
            sessionWrong += 1
            mode = "wrong"
        }

        updatedWords[currentIndex] = updatedWord
        words = updatedWords
        saveWords()
    }

    function hideCurrentWord() {
        if (mode !== "quiz" || currentIndex < 0)
            return

        const updatedWords = words.slice()
        updatedWords[currentIndex] = Object.assign({}, updatedWords[currentIndex], {
            weight: 0,
            hidden: true,
            learned: false
        })
        words = updatedWords
        saveWords()
        nextWord()
    }

    function updateEditorWords(updatedWords) {
        words = updatedWords
        shuffleQueue = []
        saveWords()
        currentIndex = -1
        selectedOption = -1
        options = []
        editor.resetConfirmation = false
        editor.factoryResetConfirmation = false
        editor.message = ""
        editor.messageKind = "info"
    }

    function openEditor() {
        if (mode === "edit") {
            editor.resetConfirmation = false
            editor.factoryResetConfirmation = false
            editor.message = ""
            editor.messageKind = "info"
            if (words.length === 0) {
                mode = "empty"
            } else {
                nextWord()
            }
        } else {
            editor.resetConfirmation = false
            editor.factoryResetConfirmation = false
            editor.message = ""
            editor.messageKind = "info"
            mode = "edit"
        }
    }

    function weightColor(weight) {
        const value = Math.max(0, Math.min(10, weight)) / 10
        let red
        let green
        let blue

        if (value <= 0.5) {
            const part = value / 0.5
            red = 0.43 + 0.57 * part
            green = 0.91 - 0.06 * part
            blue = 0.53 - 0.13 * part
        } else {
            const part = (value - 0.5) / 0.5
            red = 1.0
            green = 0.85 - 0.37 * part
            blue = 0.40 + 0.05 * part
        }

        return Qt.rgba(red, green, blue, 1)
    }


    // Single glass surface; the component draws one antialiased rounded outline.
    FrostedGlass {
        anchors.fill: parent
        radius: 24
        visible: root.mode !== "edit"
    }

    // A click on unused card space advances after feedback.
    // Interactive controls remain above this MouseArea and keep their own actions.
    MouseArea {
        anchors.fill: parent
        z: 0
        enabled: root.mode === "correct" || root.mode === "wrong"
        acceptedButtons: Qt.LeftButton
        onClicked: root.nextWord()
    }

    Item {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 10
        height: 42

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 2

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Изучено " + root.learnedCount + " из " + root.availableCount
                color: root.textPrimary
                font.pixelSize: 12
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "✓ " + root.sessionCorrect + "     × " + root.sessionWrong
                color: root.textSecondary
                font.pixelSize: 10
                horizontalAlignment: Text.AlignHCenter
            }
        }

        QQC.ToolButton {
            id: editButton
            anchors.right: parent.right
            anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            width: 36
            height: 36
            padding: 4
            focusPolicy: Qt.StrongFocus
            Accessible.name: root.mode === "edit" ? "Закрыть редактор словаря" : "Открыть редактор словаря"
            QQC.ToolTip.visible: hovered
            QQC.ToolTip.text: Accessible.name
            text: root.mode === "edit" ? "✓" : "✎"
            onClicked: root.openEditor()

            contentItem: Text {
                text: editButton.text
                color: root.textPrimary
                font.pixelSize: 16
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            background: Rectangle {
                anchors.margins: 1
                radius: width / 2
                color: editButton.down ? Qt.rgba(1, 1, 1, 0.22)
                      : editButton.hovered ? Qt.rgba(1, 1, 1, 0.16)
                      : Qt.rgba(1, 1, 1, 0.07)
                border.width: editButton.activeFocus ? 1.5 : 1
                border.color: editButton.activeFocus ? root.accentGreen
                              : Qt.rgba(1, 1, 1, 0.14)
            }
        }
    }

    ColumnLayout {
        id: quizBody
        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: progressTrack.top
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 12
        anchors.bottomMargin: 10
        spacing: 6

        ColumnLayout {
            id: quizColumn
            visible: root.mode === "quiz" || root.mode === "correct" || root.mode === "wrong"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: Math.max(0, root.width - 44)
            spacing: root.height >= 400 ? 6 : 4

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 0
            }

            Text {
                Layout.fillWidth: true
                text: "Как переводится это слово?"
                color: root.textSecondary
                font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter
            }

            Text {
                Layout.fillWidth: true
                Layout.maximumHeight: Math.min(76, root.height * 0.19)
                text: root.currentWord ? root.currentWord.ru : ""
                color: root.currentWord ? root.weightColor(root.currentWord.weight) : root.textPrimary
                font.pixelSize: Math.min(32, Math.max(22, root.width * 0.075))
                font.weight: Font.Bold
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                style: Text.Outline
                styleColor: Qt.rgba(0, 0, 0, 0.38)

                Behavior on color {
                    ColorAnimation { duration: 220 }
                }
            }

            ColumnLayout {
                id: answerList
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: Math.max(0, root.width - 44)
                Layout.maximumWidth: Math.max(0, root.width - 44)
                Layout.alignment: Qt.AlignHCenter
                spacing: root.height >= 400 ? 5 : 3

                Repeater {
                    model: root.options

                    delegate: QQC.Button {
                        id: answerButton
                        required property string modelData
                        required property int index

                        readonly property bool showsCorrect: root.mode !== "quiz"
                                                             && modelData === (root.currentWord
                                                                               ? root.currentWord.en : "")
                        readonly property bool showsWrongPick: root.mode === "wrong"
                                                               && root.selectedOption === index

                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: Math.max(0, root.width - 44)
                        Layout.maximumWidth: Math.max(0, root.width - 44)
                        Layout.preferredHeight: root.height >= 420 ? 34
                                                : root.height >= 350 ? 31 : 28
                        Layout.alignment: Qt.AlignHCenter
                        padding: 6
                        text: modelData
                        enabled: root.mode === "quiz" || root.mode === "correct" || root.mode === "wrong"
                        focusPolicy: Qt.StrongFocus
                        Accessible.name: root.mode === "quiz"
                                         ? "Выбрать ответ: " + modelData
                                         : "Продолжить к следующей карточке"
                        onClicked: {
                            if (root.mode === "quiz")
                                root.answerQuestion(index)
                            else
                                root.nextWord()
                        }

                        contentItem: Text {
                            text: answerButton.text
                            color: root.textPrimary
                            font.pixelSize: 13
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }

                        background: Rectangle {
                            radius: 10
                            color: answerButton.showsCorrect ? Qt.rgba(0.35, 0.75, 0.45, 0.34)
                                  : answerButton.showsWrongPick ? Qt.rgba(0.85, 0.30, 0.30, 0.34)
                                  : answerButton.down ? Qt.rgba(1, 1, 1, 0.22)
                                  : answerButton.hovered && answerButton.enabled ? Qt.rgba(1, 1, 1, 0.16)
                                  : Qt.rgba(1, 1, 1, 0.085)
                            border.width: answerButton.activeFocus || answerButton.showsCorrect
                                          || answerButton.showsWrongPick ? 1.5 : 1
                            border.color: answerButton.showsCorrect ? root.accentGreen
                                          : answerButton.showsWrongPick ? root.accentRed
                                          : answerButton.activeFocus ? root.accentGreen
                                          : Qt.rgba(1, 1, 1, 0.15)
                        }
                    }
                }
            }

            Text {
                visible: root.mode === "correct" || root.mode === "wrong"
                Layout.fillWidth: true
                text: "Нажмите в любом месте карточки, чтобы продолжить"
                color: root.textSecondary
                font.pixelSize: 11
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            QQC.Button {
                id: hideButton
                visible: root.mode === "quiz"
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: 26
                Layout.preferredWidth: Math.min(150, root.width - 64)
                text: "Скрыть слово"
                padding: 4
                focusPolicy: Qt.StrongFocus
                Accessible.name: "Скрыть это слово из теста"
                onClicked: root.hideCurrentWord()

                contentItem: Text {
                    text: hideButton.text
                    color: hideButton.hovered ? root.accentRed : root.textSecondary
                    font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    radius: 8
                    color: hideButton.down ? Qt.rgba(1, 0.4, 0.4, 0.17)
                          : hideButton.hovered ? Qt.rgba(1, 1, 1, 0.07)
                          : "transparent"
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 0
            }
        }

        ColumnLayout {
            visible: root.mode === "empty"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            Item { Layout.fillHeight: true }

            Text {
                Layout.fillWidth: true
                text: root.loadError.length > 0 ? "Словарь не загружен" : "Словарь пуст"
                color: root.textPrimary
                font.pixelSize: 20
                font.weight: Font.Bold
                horizontalAlignment: Text.AlignHCenter
            }

            Text {
                Layout.fillWidth: true
                text: root.loadError.length > 0 ? root.loadError : "Откройте редактор и добавьте первые слова."
                color: root.textSecondary
                font.pixelSize: 12
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }

            QQC.Button {
                Layout.alignment: Qt.AlignHCenter
                text: "Открыть словарь"
                padding: 12
                focusPolicy: Qt.StrongFocus
                onClicked: root.openEditor()
                contentItem: Text {
                    text: parent.text
                    color: root.accentGreen
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    radius: 10
                    color: Qt.rgba(0.43, 0.91, 0.53, 0.16)
                    border.width: 1
                    border.color: Qt.rgba(0.43, 0.91, 0.53, 0.44)
                }
            }

            Item { Layout.fillHeight: true }
        }

        ColumnLayout {
            visible: root.mode === "done"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            Item { Layout.fillHeight: true }

            Text {
                visible: root.availableCount > 0 && root.learnedCount >= root.availableCount
                Layout.fillWidth: true
                text: "🎉"
                color: root.textPrimary
                font.pixelSize: 42
                horizontalAlignment: Text.AlignHCenter
            }

            Text {
                Layout.fillWidth: true
                text: root.availableCount === 0 ? "Нет доступных слов" : "Все слова изучены!"
                color: root.accentGreen
                font.pixelSize: 20
                font.weight: Font.Bold
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                text: "Изучено: " + root.learnedCount + "  ·  Скрыто: " + root.hiddenCount
                color: root.textSecondary
                font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter
            }

            QQC.Button {
                Layout.alignment: Qt.AlignHCenter
                text: "Открыть словарь"
                padding: 12
                focusPolicy: Qt.StrongFocus
                onClicked: root.openEditor()
                contentItem: Text {
                    text: parent.text
                    color: root.accentGreen
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    radius: 10
                    color: Qt.rgba(0.43, 0.91, 0.53, 0.16)
                    border.width: 1
                    border.color: Qt.rgba(0.43, 0.91, 0.53, 0.44)
                }
            }

            Item { Layout.fillHeight: true }
        }
    }

    Rectangle {
        id: progressTrack
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 30
        anchors.rightMargin: 30
        anchors.bottomMargin: 14
        height: 3
        radius: 2
        color: Qt.rgba(1, 1, 1, 0.15)

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: parent.width * root.progressFraction
            radius: parent.radius
            color: root.accentGreen
            Behavior on width {
                NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
            }
        }
    }

    // Dictionary editor. The frosted-glass component owns the only rounded edge.
    Item {
        id: editor
        visible: root.mode === "edit"
        anchors.fill: parent

        property string message: ""
        property string messageKind: "info" // info | warning | success | error
        property bool resetConfirmation: false
        property bool factoryResetConfirmation: false

        FrostedGlass {
            anchors.fill: parent
            radius: 24
            cardOpacity: 0.96
            tintOpacity: 0.82
            blurAmount: 0.96
            blurMax: 52
        }

        function addWord() {
            const english = englishField.text.trim()
            const russian = russianField.text.trim()

            if (english.length === 0 || russian.length === 0) {
                message = "Заполните оба поля."
                messageKind = "error"
                return
            }

            const duplicate = root.words.some(word =>
                root.normalizeAnswer(word.en) === root.normalizeAnswer(english)
                && root.normalizeAnswer(word.ru) === root.normalizeAnswer(russian))

            if (duplicate) {
                message = "Такая пара уже есть в словаре."
                messageKind = "error"
                return
            }

            const updatedWords = root.words.slice()
            updatedWords.push({ en: english, ru: russian, weight: 10, hidden: false, learned: false })
            root.updateEditorWords(updatedWords)
            englishField.clear()
            russianField.clear()
            englishField.forceActiveFocus()
        }

        function deleteWord(wordIndex) {
            if (wordIndex < 0 || wordIndex >= root.words.length)
                return

            const updatedWords = root.words.slice()
            updatedWords.splice(wordIndex, 1)
            root.updateEditorWords(updatedWords)
        }

        function restoreWord(wordIndex) {
            if (wordIndex < 0 || wordIndex >= root.words.length)
                return

            const updatedWords = root.words.slice()
            const restored = Object.assign({}, updatedWords[wordIndex], {
                hidden: false,
                learned: false,
                weight: 10
            })
            updatedWords[wordIndex] = restored
            root.updateEditorWords(updatedWords)
        }

        function resetProgress() {
            const resetWords = root.words.map(word => ({
                en: word.en,
                ru: word.ru,
                weight: 10,
                hidden: false,
                learned: false
            }))

            root.updateEditorWords(resetWords)
            root.sessionCorrect = 0
            root.sessionWrong = 0
            root.currentIndex = -1
            root.selectedOption = -1
            root.options = []
            resetConfirmation = false
            factoryResetConfirmation = false
            messageKind = "success"
            message = "Прогресс полностью сброшен. Все слова снова доступны."
        }

        function restoreFactoryDefaults() {
            const factoryWords = root.factoryDefaultWords.map(word => ({
                en: word.en,
                ru: word.ru,
                weight: 10,
                hidden: false,
                learned: false
            }))

            root.updateEditorWords(factoryWords)
            root.sessionCorrect = 0
            root.sessionWrong = 0
            root.currentIndex = -1
            root.selectedOption = -1
            root.options = []
            resetConfirmation = false
            factoryResetConfirmation = false
            messageKind = "success"
            message = "Заводской словарь восстановлен: " + factoryWords.length + " исходных слов."
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Редактор словаря"
                    color: root.textPrimary
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }

                QQC.Button {
                    id: donationButton
                    Layout.preferredWidth: 104
                    Layout.preferredHeight: 28
                    padding: 5
                    text: "♡ Поддержать"
                    Accessible.name: "Поддержать разработку криптовалютным пожертвованием"
                    onClicked: root.donationDialogOpen = true

                    contentItem: Text {
                        text: donationButton.text
                        color: "#f1b3c2"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }

                    background: Rectangle {
                        radius: 9
                        color: donationButton.down ? Qt.rgba(0.95, 0.49, 0.62, 0.25)
                              : donationButton.hovered ? Qt.rgba(0.95, 0.49, 0.62, 0.17)
                              : Qt.rgba(0.95, 0.49, 0.62, 0.10)
                        border.width: donationButton.activeFocus ? 1.5 : 1
                        border.color: Qt.rgba(0.95, 0.63, 0.72, 0.42)
                    }
                }

                QQC.ToolButton {
                    id: closeEditorButton
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    padding: 0
                    text: "×"
                    Accessible.name: "Закрыть редактор словаря"
                    focusPolicy: Qt.StrongFocus
                    onClicked: root.openEditor()

                    contentItem: Text {
                        text: closeEditorButton.text
                        color: root.textSecondary
                        font.pixelSize: 18
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    background: Rectangle {
                        radius: 14
                        color: closeEditorButton.down ? Qt.rgba(1, 1, 1, 0.18)
                              : closeEditorButton.hovered ? Qt.rgba(1, 1, 1, 0.10)
                              : "transparent"
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 7

                QQC.TextField {
                    id: englishField
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 36
                    placeholderText: "English"
                    maximumLength: 80
                    selectByMouse: true
                    font.pixelSize: 12
                    color: root.textPrimary
                    placeholderTextColor: root.textSubtle
                    selectionColor: "#53647b"
                    selectedTextColor: "#ffffff"
                    leftPadding: 10
                    rightPadding: 10
                    Accessible.name: "Английское слово"
                    onAccepted: russianField.forceActiveFocus()

                    background: Rectangle {
                        radius: 9
                        color: "#202027"
                        border.width: englishField.activeFocus ? 1.5 : 1
                        border.color: englishField.activeFocus ? root.accentGreen
                                      : Qt.rgba(1, 1, 1, 0.16)
                    }
                }

                QQC.TextField {
                    id: russianField
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 36
                    placeholderText: "По-русски"
                    maximumLength: 80
                    selectByMouse: true
                    font.pixelSize: 12
                    color: root.textPrimary
                    placeholderTextColor: root.textSubtle
                    selectionColor: "#53647b"
                    selectedTextColor: "#ffffff"
                    leftPadding: 10
                    rightPadding: 10
                    Accessible.name: "Перевод на русский"
                    onAccepted: editor.addWord()

                    background: Rectangle {
                        radius: 9
                        color: "#202027"
                        border.width: russianField.activeFocus ? 1.5 : 1
                        border.color: russianField.activeFocus ? root.accentGreen
                                      : Qt.rgba(1, 1, 1, 0.16)
                    }
                }

                QQC.Button {
                    id: addWordButton
                    Layout.preferredWidth: 88
                    Layout.preferredHeight: 36
                    text: "+ Добавить"
                    padding: 6
                    focusPolicy: Qt.StrongFocus
                    Accessible.name: "Добавить слово в словарь"
                    onClicked: editor.addWord()

                    contentItem: Text {
                        text: addWordButton.text
                        color: root.accentGreen
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    background: Rectangle {
                        radius: 9
                        color: addWordButton.down ? Qt.rgba(0.43, 0.91, 0.53, 0.30)
                              : addWordButton.hovered ? Qt.rgba(0.43, 0.91, 0.53, 0.23)
                              : Qt.rgba(0.43, 0.91, 0.53, 0.15)
                        border.width: addWordButton.activeFocus ? 1.5 : 1
                        border.color: Qt.rgba(0.43, 0.91, 0.53, 0.52)
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: wordList
                    anchors.fill: parent
                    clip: true
                    model: root.words
                    spacing: 3
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.VerticalFlick

                    delegate: RowLayout {
                        required property var modelData
                        required property int index

                        width: Math.max(0, wordList.width - 16)
                        height: 25
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: 27
                            Layout.preferredHeight: 19
                            radius: 10
                            color: Qt.rgba(1, 1, 1, 0.055)
                            border.width: 1
                            border.color: modelData.hidden ? Qt.rgba(1, 0.48, 0.48, 0.70)
                                                            : root.weightColor(modelData.weight)

                            Text {
                                anchors.centerIn: parent
                                text: modelData.hidden ? "×" : String(modelData.weight)
                                color: modelData.hidden ? root.accentRed
                                                        : root.weightColor(modelData.weight)
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modelData.ru + "  —  " + modelData.en
                            color: modelData.hidden ? root.textSubtle : root.textPrimary
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                        }

                        QQC.ToolButton {
                            id: restoreWordButton
                            visible: modelData.hidden
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            padding: 0
                            text: "↶"
                            Accessible.name: "Вернуть слово " + modelData.ru
                            QQC.ToolTip.visible: hovered
                            QQC.ToolTip.text: "Вернуть в тест"
                            onClicked: editor.restoreWord(index)

                            contentItem: Text {
                                text: restoreWordButton.text
                                color: root.accentGreen
                                font.pixelSize: 15
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }

                            background: Rectangle {
                                radius: 12
                                color: restoreWordButton.down ? Qt.rgba(0.43, 0.91, 0.53, 0.28)
                                      : restoreWordButton.hovered ? Qt.rgba(0.43, 0.91, 0.53, 0.19)
                                      : Qt.rgba(0.43, 0.91, 0.53, 0.10)
                            }
                        }

                        Item {
                            visible: !modelData.hidden
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                        }

                        QQC.ToolButton {
                            id: deleteWordButton
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            padding: 0
                            text: "×"
                            Accessible.name: "Удалить слово " + modelData.ru
                            QQC.ToolTip.visible: hovered
                            QQC.ToolTip.text: "Удалить слово"
                            onClicked: editor.deleteWord(index)

                            contentItem: Text {
                                text: deleteWordButton.text
                                color: deleteWordButton.hovered ? root.accentRed : root.textSecondary
                                font.pixelSize: 16
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }

                            background: Rectangle {
                                radius: 12
                                color: deleteWordButton.down ? Qt.rgba(1, 0.4, 0.4, 0.28)
                                      : deleteWordButton.hovered ? Qt.rgba(1, 0.4, 0.4, 0.17)
                                      : Qt.rgba(1, 1, 1, 0.055)
                            }
                        }
                    }

                    QQC.ScrollBar.vertical: QQC.ScrollBar {
                        id: wordListScrollBar
                        policy: QQC.ScrollBar.AsNeeded
                        interactive: true
                        width: 6
                        padding: 1

                        background: Rectangle {
                            radius: 3
                            color: Qt.rgba(1, 1, 1, 0.035)
                        }

                        contentItem: Rectangle {
                            implicitWidth: 4
                            radius: 3
                            color: wordListScrollBar.pressed ? root.accentGreen
                                  : wordListScrollBar.hovered ? Qt.rgba(0.72, 0.91, 0.79, 0.78)
                                  : Qt.rgba(0.72, 0.91, 0.79, 0.48)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.16)
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 24
                    visible: root.words.length === 0
                    text: "Слов пока нет. Добавьте первое слово выше."
                    color: root.textSubtle
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumHeight: 28
                Layout.preferredHeight: editor.message.length > 0 ? 38 : 30
                Layout.maximumHeight: 42
                text: editor.message.length > 0
                      ? editor.message
                      : "Изученное слово больше не появляется в тесте. Скрытые слова можно вернуть кнопкой ↶."
                color: editor.messageKind === "success" ? root.accentGreen
                      : editor.messageKind === "warning" ? root.accentWarning
                      : editor.messageKind === "error" ? root.accentRed
                      : root.textSubtle
                font.pixelSize: 10
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                QQC.Button {
                    id: resetProgressButton
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    text: editor.resetConfirmation ? "Подтвердить" : "Сбросить прогресс"
                    padding: 8
                    focusPolicy: Qt.StrongFocus
                    Accessible.name: editor.resetConfirmation
                                      ? "Подтвердить сброс прогресса" : "Сбросить весь прогресс"
                    onClicked: {
                        if (editor.resetConfirmation) {
                            editor.resetProgress()
                        } else {
                            editor.factoryResetConfirmation = false
                            editor.resetConfirmation = true
                            editor.messageKind = "warning"
                            editor.message = "Нажмите «Подтвердить» ещё раз, чтобы обнулить прогресс "
                                             + "и вернуть скрытые слова."
                        }
                    }

                    contentItem: Text {
                        text: resetProgressButton.text
                        color: root.textPrimary
                        font.pixelSize: 11
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }

                    background: Rectangle {
                        radius: 10
                        color: resetProgressButton.down ? Qt.rgba(1, 1, 1, 0.22)
                              : resetProgressButton.hovered ? Qt.rgba(1, 1, 1, 0.16)
                              : Qt.rgba(1, 1, 1, 0.09)
                        border.width: resetProgressButton.activeFocus ? 1.5 : 1
                        border.color: Qt.rgba(1, 1, 1, 0.22)
                    }
                }

                QQC.Button {
                    id: factoryResetButton
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    text: editor.factoryResetConfirmation ? "Подтвердить" : "Заводские настройки"
                    padding: 7
                    focusPolicy: Qt.StrongFocus
                    Accessible.name: editor.factoryResetConfirmation
                                      ? "Подтвердить восстановление заводского словаря"
                                      : "Восстановить заводской словарь из " + root.factoryDefaultWords.length + " исходных слов"
                    onClicked: {
                        if (editor.factoryResetConfirmation) {
                            editor.restoreFactoryDefaults()
                        } else {
                            editor.resetConfirmation = false
                            editor.factoryResetConfirmation = true
                            editor.messageKind = "warning"
                            editor.message = "Нажмите «Подтвердить», чтобы удалить пользовательские слова "
                                             + "и восстановить исходный словарь из " + root.factoryDefaultWords.length + " слов."
                        }
                    }

                    contentItem: Text {
                        text: factoryResetButton.text
                        color: factoryResetButton.activeFocus ? root.accentRed : root.accentWarning
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }

                    background: Rectangle {
                        radius: 10
                        color: factoryResetButton.down ? Qt.rgba(1, 0.48, 0.40, 0.28)
                              : factoryResetButton.hovered ? Qt.rgba(1, 0.48, 0.40, 0.18)
                              : Qt.rgba(1, 1, 1, 0.07)
                        border.width: factoryResetButton.activeFocus ? 1.5 : 1
                        border.color: Qt.rgba(1, 0.65, 0.48, 0.36)
                    }
                }
            }
        }
    }

    DonationDialog {
        id: donationDialog
        anchors.fill: parent
        z: 1000
        visible: root.donationDialogOpen
        onDismissed: root.donationDialogOpen = false
    }

}
