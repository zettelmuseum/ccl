;;; Static CCL EEP-table generator.
;;; This is loaded into the already booted ARM64 image.  Do not load the
;;; complete l0-cfm-support FASL here: it also redefines kernel primitives.

(in-package "CCL")

(defvar *eeps* nil)

(defun eeps ()
  (or *eeps*
      (setq *eeps* (make-hash-table :test #'equal))))

(defun generate-external-functions (path)
  (let ((names nil))
    (maphash (lambda (name entry)
               (declare (ignore entry))
               (push name names))
             (eeps))
    (unless names
      (error "No external entry points were registered in this CCL image"))
    (with-open-file (stream path
                            :direction :output
                            :if-exists :supersede
                            :if-does-not-exist :create)
      (dolist (name (sort names #'string<))
        (unless (and (stringp name)
                     (> (length name) 0)
                     (every (lambda (ch)
                              (or (alphanumericp ch) (char= ch #\_)))
                            name))
          (error "External symbol is not a C identifier: ~s" name))
        (format stream "~&extern void * ~a();" name))
      (format stream "~&external_function external_functions[] = {")
      (dolist (name (sort names #'string<))
        (format stream "~&~t{~s,(void *)~a}," name name))
      (format stream "~&~t{0,0}~&};"))
    (format t "Generated static lookup table for ~d CCL EEPs.~%" (length names))
    (length names)))
