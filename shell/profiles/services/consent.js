// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at os/installer/ui/tongues.js, which has the same shape. What somebody agrees to, in the languages of the installer
.pragma library

// English: { language: words }
const words = {
    "Help to repair Muda": {
        es: "Ayuda a reparar Muda",
        pt: "Ajude a reparar o Muda",
        de: "Hilf mit, Muda zu reparieren"
    },
    "Report what breaks": {
        es: "Avisar de lo que falla",
        pt: "Comunicar o que falha",
        de: "Melden, was nicht geht"
    },
    "When a part of Muda fails, this computer tells it by itself: which part, the line in our program, how often, and how the installation and updates went. With it go the version and style of Muda, the model of this computer, its graphics card and Wi-Fi chip. Never your name, your files, your windows, your networks or anything you wrote. It goes to a public box at ntfy.sh that anybody can read, and that service sees your internet address. This switch turns all of it off.": {
        es: "Cuando falla una parte de Muda, este PC lo avisa por sí mismo: qué parte, la línea en nuestro programa, cuántas veces, y cómo fueron la instalación y las actualizaciones. Con ello van la versión y el estilo de Muda, el modelo de este PC, su tarjeta gráfica y su chip de Wi-Fi. Nunca tu nombre, tus archivos, tus ventanas, tus redes ni nada que hayas escrito. Va a un buzón público en ntfy.sh que cualquiera puede leer, y ese servicio ve tu dirección de internet. Este interruptor lo apaga todo.",
        pt: "Quando uma parte do Muda falha, este PC comunica-o automaticamente: que parte, a linha no nosso programa, quantas vezes, e como correram a instalação e as atualizações. Com isso vão a versão e o estilo do Muda, o modelo deste PC, a placa gráfica e o chip de Wi-Fi. Nunca o seu nome, os seus ficheiros, as suas janelas, as suas redes nem nada que tenha escrito. Vai para uma caixa pública em ntfy.sh que qualquer pessoa pode ler, e esse serviço vê o seu endereço de internet. Este interruptor desliga tudo isto.",
        de: "Wenn ein Teil von Muda ausfällt, meldet dieser PC das von selbst: welcher Teil, die Zeile in unserem Programm, wie oft, und wie die Installation und die Updates gelaufen sind. Dazu kommen Version und Stil von Muda, das Modell dieses PCs, seine Grafikkarte und sein WLAN-Chip. Niemals dein Name, deine Dateien, deine Fenster, deine Netzwerke oder etwas, das du geschrieben hast. Es geht an ein öffentliches Postfach bei ntfy.sh, das jeder lesen kann, und dieser Dienst sieht deine Internetadresse. Dieser Schalter stellt das alles ab."
    },
    "What was sent is in Settings, Privacy, Diagnostics.": {
        es: "Lo que se envió está en Settings, Privacy, Diagnostics.",
        pt: "O que foi enviado está em Settings, Privacy, Diagnostics.",
        de: "Was gesendet wurde, steht unter Settings, Privacy, Diagnostics."
    },
    "That was not kept. Please try again": {
        es: "No se pudo guardar. Inténtalo otra vez",
        pt: "Não foi possível guardar. Tente de novo",
        de: "Das wurde nicht gespeichert. Bitte versuche es noch einmal"
    }
};

function say(english, languages) {
    const language = String(languages[0] ?? "").slice(0, 2);
    return words[english]?.[language] ?? english;
}
