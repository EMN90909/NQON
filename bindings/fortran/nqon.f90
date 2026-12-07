! SPDX-License-Identifier: Apache-2.0
module nqon_mod
  use, intrinsic :: iso_c_binding
  implicit none

  interface
    function nqon_c_validate(src, slen) bind(C, name="nqon_c_validate")
      import :: c_char, c_size_t, c_int
      character(kind=c_char), dimension(*), intent(in) :: src
      integer(c_size_t), value :: slen
      integer(c_int) :: nqon_c_validate
    end function nqon_c_validate
  end interface
end module nqon_mod

program test_nqon
  use, intrinsic :: iso_c_binding
  use nqon_mod
  implicit none
  character(len=256) :: buf
  integer :: rc, ios, n

  buf = 'name = demo version = > private = true packages { forge = ">" } platforms = [linux windows macos]'
  n = len_trim(buf)
  rc = nqon_c_validate(buf, int(n, c_size_t))
  if (rc /= 0) stop 1
  rc = nqon_c_validate('a=', int(2, c_size_t))
  if (rc == 0) stop 2
  print '(A)', 'FORTRAN_BINDINGS_OK'
end program test_nqon
