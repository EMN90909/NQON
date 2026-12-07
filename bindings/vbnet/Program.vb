' SPDX-License-Identifier: Apache-2.0
Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.IO
Imports System.Text
Imports System.Text.RegularExpressions

Public Module NqonVb
    Private ReadOnly NumberRx As New Regex("^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$", RegexOptions.Compiled)

    Private Function IsBareStop(c As Char, nxt As Char) As Boolean
        Dim u = AscW(c)
        If u <= &H20 OrElse u = &H7F Then Return True
        If c = """"c OrElse c = "\"c OrElse c = ","c OrElse c = "="c OrElse c = "{"c OrElse c = "}"c OrElse c = "["c OrElse c = "]"c Then Return True
        Return c = "/"c AndAlso (nxt = "/"c OrElse nxt = "*"c)
    End Function

    Public Function Parse(s As String) As Dictionary(Of String, Object)
        Dim i = 0, depth = 0, n = s.Length
        Dim skipTrivia = Sub()
            While i < n
                Dim c = s(i)
                If c = " "c OrElse c = vbTab(0) OrElse c = vbLf(0) OrElse c = vbCr(0) Then
                    i += 1
                ElseIf c = "/"c AndAlso i + 1 < n AndAlso s(i + 1) = "/"c Then
                    i += 2 : While i < n AndAlso s(i) <> vbLf(0) : i += 1 : End While
                ElseIf c = "/"c AndAlso i + 1 < n AndAlso s(i + 1) = "*"c Then
                    i += 2 : Dim closed = False
                    While i + 1 < n
                        If s(i) = "*"c AndAlso s(i + 1) = "/"c Then i += 2 : closed = True : Exit While
                        i += 1
                    End While
                    If Not closed Then Throw New Exception("unterminated block comment")
                Else
                    Exit While
                End If
            End While
        End Sub

        Dim parseStr As Func(Of String) = Function()
            i += 1
            Dim sb As New StringBuilder()
            While i < n
                Dim c = s(i) : i += 1
                If c = """"c Then Return sb.ToString()
                If c = "\"c Then
                    Dim e = s(i) : i += 1
                    Select Case e
                        Case """"c, "\"c, "/"c : sb.Append(e)
                        Case "n"c : sb.Append(vbLf)
                        Case "r"c : sb.Append(vbCr)
                        Case "t"c : sb.Append(vbTab)
                        Case Else : Throw New Exception("invalid escape")
                    End Select
                Else
                    sb.Append(c)
                End If
            End While
            Throw New Exception("unterminated string")
        End Function

        Dim parseKey As Func(Of String) = Function()
            If s(i) = """"c Then Return parseStr()
            Dim start = i
            i += 1
            While i < n AndAlso (Char.IsLetterOrDigit(s(i)) OrElse s(i) = "_"c OrElse s(i) = "-"c) : i += 1 : End While
            Return s.Substring(start, i - start)
        End Function

        Dim parseEntries As Func(Of Boolean, Dictionary(Of String, Object)) = Nothing
        Dim parseArray As Func(Of List(Of Object)) = Nothing
        Dim parseVal As Func(Of Object) = Nothing

        parseEntries = Function(exp As Boolean)
            depth += 1
            Dim d As New Dictionary(Of String, Object)()
            While True
                skipTrivia()
                If Not exp AndAlso i >= n Then Exit While
                If exp AndAlso i < n AndAlso s(i) = "}"c Then i += 1 : Exit While
                Dim k = parseKey()
                skipTrivia()
                Dim v As Object
                If s(i) = "="c Then : i += 1 : v = parseVal()
                ElseIf s(i) = "{"c Then : i += 1 : v = parseEntries(True)
                Else : Throw New Exception("expected '=' or '{'")
                End If
                If d.ContainsKey(k) Then Throw New Exception("duplicate key")
                d(k) = v
                skipTrivia()
                If i < n AndAlso s(i) = ","c Then i += 1
            End While
            depth -= 1
            Return d
        End Function

        parseArray = Function()
            i += 1
            Dim lst As New List(Of Object)()
            While True
                skipTrivia()
                If i < n AndAlso s(i) = "]"c Then i += 1 : Exit While
                lst.Add(parseVal())
                skipTrivia()
                If i < n AndAlso s(i) = ","c Then i += 1
            End While
            Return lst
        End Function

        parseVal = Function()
            skipTrivia()
            Dim c = s(i)
            If c = """"c Then Return parseStr()
            If c = "{"c Then : i += 1 : Return parseEntries(True) : End If
            If c = "["c Then Return parseArray()
            Dim start = i
            While i < n AndAlso Not IsBareStop(s(i), If(i + 1 < n, s(i + 1), ChrW(0))) : i += 1 : End While
            Dim tok = s.Substring(start, i - start)
            If tok = "true" Then Return True
            If tok = "false" Then Return False
            If tok = "null" Then Return Nothing
            If NumberRx.IsMatch(tok) Then Return Double.Parse(tok, CultureInfo.InvariantCulture)
            Return tok
        End Function

        skipTrivia()
        If i < n AndAlso s(i) = "{"c Then i += 1 : Return parseEntries(True)
        Return parseEntries(False)
    End Function

    Public Sub Main()
        Dim doc = Parse(File.ReadAllText("../../examples/project-latest.nqon"))
        If CStr(doc("name")) <> "demo" OrElse CStr(doc("version")) <> ">" OrElse CBool(doc("private")) <> True Then
            Throw New Exception("VB.NET mismatch")
        End If
        Console.WriteLine("VBNET_BINDINGS_OK")
    End Sub
End Module
