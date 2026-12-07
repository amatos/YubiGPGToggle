//
//  AboutText.swift
//  Cheese-Steak
//
//  The text shown in the About window (AboutView.swift): what the app is for,
//  the copyright line, and the license.
//
//  This file is shared between the app and the unit tests (see the
//  CheeseSteakCore folder). The license text must match the LICENSE file at
//  the repository root; AboutTextTests checks that.
//

import Foundation

enum AboutText {
    static let purpose = """
        Keeps exactly one YubiKey's OpenPGP applet active. At the desk, the primary \
        key's OpenPGP is on and the laptop key's is off. Away from the desk, the \
        laptop key's OpenPGP is on. Both keys hold the same subkeys, so gpg works \
        either way.
        """

    static let copyright = "Copyright © 2026 Alberth Matos. Released under the MIT License."

    static let license = """
        MIT License

        Copyright (c) 2026 Alberth Matos

        Permission is hereby granted, free of charge, to any person obtaining a copy
        of this software and associated documentation files (the "Software"), to deal
        in the Software without restriction, including without limitation the rights
        to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
        copies of the Software, and to permit persons to whom the Software is
        furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all
        copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
        IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
        FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
        AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
        LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
        OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
        SOFTWARE.
        """
}
