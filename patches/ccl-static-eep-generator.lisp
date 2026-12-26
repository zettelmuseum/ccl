;;; Export CCL's registered external entry points to the static kernel table.
;;; CCL provides the EEP registry through the predefined (EEPS) function.
;;; Use a distinct name: GENERATE-EXTERNAL-FUNCTIONS is reserved by the kernel.

(in-package "CCL")

(defun generate-static-eep-table (path)
  (let ((names nil))
    (maphash (lambda (name entry)
               (declare (ignore entry))
               (push name names))
             (eeps))
    (unless names
      (error "No external entry points were registered in this CCL image"))
    (setf names (sort names #'string<))
    (with-open-file (stream path
                            :direction :output
                            :if-exists :supersede
                            :if-does-not-exist :create)
      (dolist (name names)
        (unless (and (stringp name)
                     (> (length name) 0)
                     (every (lambda (ch)
                              (or (alphanumericp ch) (char= ch #\_)))
                            name))
          (error "External symbol is not a C identifier: ~s" name))
        (format stream "~&extern void * ~a();" name))
      (format stream "~&external_function external_functions[] = {")
      (dolist (name names)
        (format stream "~&~t{~s,~a}," name name))
      (format stream "~&~t{0,0}~&};"))
    (format t "Generated static lookup table for ~d CCL EEPs.~%" (length names))
    (length names)))
